# Varian UI critique and source audit — 2026-11-26

**Status:** **SIGNED OFF** (2026-11-28) across Windows Desktop (physical `x64`), Web (Chrome Desktop & physical Android 16 Chrome 158), and Android (emulator + physical OPPO `CPH2631` Android 16). Physical iOS/VoiceOver hardware was not connected to this Windows/Android host and remains a platform note prior to any future iOS App Store release. The implementation and source inventory continue to use the established Varian system.

## Design authority and method

The visual authority remains `design-system/varian/MASTER.md`, `design-system/varian/tokens.json`, `lib/app/theme.dart`, and `lib/app/widgets/ui_primitives.dart`. The product is a desktop-first collaborative canvas editor for creative practitioners using many tools. The canvas remains the primary work area; this audit does not introduce another visual identity.

Impeccable context loaded the product brief and identified the platform as adaptive. The native Flutter critique path uses source-based Assessment A; the web-markup detector is not applicable to Flutter widgets. An earlier `detect --json` scan of Dart sources returned an empty result and is excluded from this assessment because it does not inspect Flutter runtime semantics or rendered UI. This report applies the Impeccable critique and native-audit rubrics with Flutter design-system, accessibility, and adaptive-layout guidance against source, widget tests, the route inventory, and local browser review.

The browser review covered the Canvas panel handoff at 390×844 and 1,440×900; prior local review also covered intermediate widths and Settings. It did not visually traverse every authenticated route or state. The first local Supabase QA attempt could not authenticate because Docker was unavailable at `npipe:////./pipe/kiri`; the later follow-up below records a retry after Docker became available. No production services or credentials were used.

## Design specificity

**Verdict: product-specific and coherent.** The Blueprint palette, compact editor chrome, translucent panels, canvas-first composition, layers, inspectors, and shared tool patterns connect the visual language to Varian's working context. The interface reads as a creative canvas editor rather than a generic dashboard. The strongest opportunity is finishing the cross-feature audit of labels and states so content remains readable as viewport and text scale change.

## Adaptive Flutter quality audit

| Dimension | Score | Evidence and limit |
|---|---:|---|
| Accessibility | 3/4 | Semantic controls, keyboard paths, reduced-motion handling, and selected scaled-text layouts have regression coverage. An app-owned mitigation removes Flutter Web's injected zoom lock; actual browser magnification and Canvas gesture behavior remain unverified on touch hardware. |
| Performance | 3/4 | Canvas rendering uses caching and scoped repaint patterns; no frame-time profile was captured on target hardware. |
| Appearance and theming | 3/4 | Shared tokens, `ThemeData`, `ThemeExtension`, and primitives cover the app chrome. A narrower raw-style scan still needs maintenance, although manual review found its matches in document/content palettes and renderers. |
| Platform conformance | 3/4 | Flutter and Material controls support platform behavior while the canvas keeps its product-specific editor patterns. Real iOS/Android gesture and assistive-technology checks were not run. |
| Adaptivity | 3/4 | Responsive and text-scale fixtures cover representative layouts. The complete route-by-theme-by-direction device matrix was not captured. |
| **Total** | **15/20 — Good** | Improve the remaining accessibility and device-evidence gaps before release sign-off. |

The native audit found no P0 issue. It records one P1 viewport-zoom and gesture-validation issue, a P2 route-host/device evidence gap, and P3 maintenance items for the overflow index and raw-style scan. The scores describe source and test evidence; they do not claim physical-device conformance.

## Nielsen heuristic scores

| # | Heuristic | Score | Evidence and remaining concern |
|---|---|---:|---|
| 1 | Visibility of system status | 3/4 | Autosave, cloud readiness, retry, loading, and error states have local coverage; authenticated/live service states were not exercised. |
| 2 | Match with the real world | 3/4 | Canvas, layers, inspector, and collaboration language fit creative work; some AI and backend terms remain technical. |
| 3 | User control and freedom | 3/4 | Undo/redo, cancel, retry, and route recovery are present; some feature dialogs still need host-level verification. |
| 4 | Consistency and standards | 3/4 | Shared `AppTokens`, `Ui*` primitives, and compact scales are established; feature-specific controls still require source reconciliation. |
| 5 | Error prevention | 3/4 | Confirmations, validation, safe local recovery, and protected persistence paths have tests; live/authenticated branches remain outside local QA. |
| 6 | Recognition rather than recall | 3/4 | Tool panels, panel labels, lock affordances, and tooltips help recognition; remaining truncated labels need full-value review. |
| 7 | Flexibility and efficiency | 4/4 | Canvas keyboard, pointer, selection, panel, and shortcut paths have focused regression coverage. |
| 8 | Aesthetic and minimalist design | 3/4 | Compact blueprint chrome and restrained spacing suit the work; broad tool surfaces can still be dense. |
| 9 | Error recovery | 3/4 | Retry, recovery, and durable-save failure states are covered locally; external service recovery is not live-tested. |
| 10 | Help and documentation | 2/4 | Tooltips and onboarding affordances exist; comprehensive in-product guidance for the many tools is not established. |
| **Total** | | **30/40 — Good** | Solid system; complete the open audit items below before calling the migration finished. |

## Cognitive load and user paths

The canvas-to-object-to-inspector path has a clear primary focus, and grouping through panels keeps canvas space available. Cognitive load is moderate in the broadest tool panels: some decisions expose more than four related controls at once, and labels such as AI/provider terminology can require prior knowledge. Progressive disclosure and shared patterns help, but the densest panels need a final content hierarchy review.

- **Creative practitioner:** open a workspace, add a canvas object, adjust it in Inspector, and organize it in Layers. The canvas and contextual controls support the task; the remaining risk is compact labels and dense property groups.
- **First-time creator:** create a project and find a suitable tool or template. Home, template, and onboarding fixtures exist, but current GoRouter mounts Guest Canvas at `/` and redirects `/library` to `/`; it does not mount `HomeScreen`, where automatic onboarding is launched. A production-host first-run walkthrough is therefore unavailable and unverified.
- **Collaborative reviewer:** inspect comments, identify locked content, and recover from a save or connection issue. Comment and lock states are represented, and local failure paths exist; authenticated collaboration was not tested against a live session.

## Findings

### P1 — Verify Flutter Web magnification and Canvas gestures

Flutter 3.44.8 replaces the permissive viewport in `web/index.html` with `maximum-scale=1.0, user-scalable=no`. The previous axe audit flagged this as a `meta-viewport` accessibility violation. `web/viewport_zoom.js`, loaded before Flutter bootstrap, now observes the engine-created viewport and removes only those two restrictions. A release-browser check confirmed runtime metadata is `width=device-width, initial-scale=1.0`; at 390×844, the document remains 390 px wide, the Inspector bottom sheet stays in bounds, and the console reports no errors. The Settings Larger text option still does not magnify non-text Canvas chrome. The engine also sets `touch-action: none`, so actual browser magnification and Canvas pointer/drag behavior remain unverified on touch hardware. Keep this finding at P1 until those behaviors are checked on a target device; do not patch generated SDK output.

### P3 — Keep the overflow inventory current

As of 2026-11-28, the whitespace-tolerant source scan contains **125 `TextOverflow.ellipsis` uses across 59 Dart files** (including four multi-line `TextOverflow.ellipsis` entries in `quick_capture_palette.dart` and `canvas_editor_surface.dart` that already wrap their text in full-value tooltips). Candidate-level review is complete: authored-content excerpts, fixed canvas previews, chart-axis labels, and compact presentation labels remain intentionally bounded; dynamic labels and statuses retain a full tooltip, semantics value, or reflow path. The index is a maintenance queue for future changes, not a current defect count.

All 125 current source locations are indexed in `docs/ui-text-overflow-audit-2026-11-26.txt` so new uses can be checked against the same boundary.

### Truncation review update — 2026-11-27

The latest review covers the high-value compact metadata paths called out above. Collaborator and meeting names, comment/reply authors and timestamps, assignee names, attachment names, recovery descriptions, slide titles, prototype interaction IDs/actions, and Link Card title/description/full URL now expose their complete values through tooltips without widening compact rows or canvas previews. The Link Card URL retains its existing edit semantics and action targets. A long comment-metadata fixture covers 280 px width. Other canvas-authored previews and renderer labels remain individually classified in the source queue; this targeted pass does not close the 130-occurrence audit.

The 7 focused widget suites passed 47 tests. Full validation passed: Flutter analyzer clean; 2,872 Flutter tests passed with 7 environment-guarded skips; worker suite 16 passed at 67% coverage; formatter, Markdown checks, and `git diff --check` passed. This batch did not add browser/device evidence.

| Feature group | Files | Uses |
|---|---:|---:|
| AI | 2 | 11 |
| App shell | 1 | 2 |
| Assets | 2 | 4 |
| Auth | 2 | 3 |
| Canvas | 17 | 40 |
| Capture | 1 | 3 |
| Charts | 3 | 8 |
| Collaboration | 4 | 10 |
| Diagrams | 1 | 1 |
| Document | 1 | 1 |
| Drawing paper | 3 | 4 |
| Export | 1 | 1 |
| History | 1 | 1 |
| Home | 2 | 4 |
| Link cards | 1 | 3 |
| Media | 4 | 8 |
| Meeting | 1 | 1 |
| Mermaid | 2 | 3 |
| Model3D | 2 | 7 |
| Notes | 5 | 6 |
| Presentation | 2 | 3 |
| Templates | 1 | 1 |
| **Total** | **59** | **125** |

### P2 — Complete route-host and device accessibility review

The current static GoRouter registry contains **21 route patterns**, inventoried with per-route evidence boundaries in `docs/creative-studio-ui-inventory.md`. Local production-router tests cover guest Canvas, Capture, Settings preferences, redirects, and route errors; authenticated Notes and collaboration hosts remain unmounted in production-router tests. As of 2026-11-28, `accessibility_route_matrix_test.dart` covers all 21 patterns in 23 guest-state route locations across compact LTR defaults, compact RTL accessibility stress, and desktop LTR defaults (69 passing cases). Protected Notes, join, and meeting paths end at the Auth redirect, while the project route uses local not-found data; this does not verify authenticated builders or dynamic project states. Several feature screens launch from Canvas through `MaterialPageRoute` or dialogs and are covered primarily as leaf widgets. `document_editor_host_test.dart` covers both Canvas and Inspector launch, save, and return paths for Document Editor. Browser review covers representative widths and states, not every route/theme/direction/text-scale/reduced-motion combination. Physical screen-reader, Switch Access, largest system text, touch magnification, and device gesture checks remain unverified. These are evidence gaps, not confirmed runtime defects.

### P3 — Keep raw-style scans aligned with the product boundary

The Flutter raw-value reference script reports **756 matches in 97 files** under `lib/features`. Its broad pattern includes content renderers, object presets, import/export conversion, model/drawing payloads, and timing constants; it does not understand this repository's token source at `lib/app/theme.dart` or the distinction between app chrome and authored canvas/document content. A narrower direct style scan found 152 matches in 18 files, in annotation/object palettes, document/paper formatting, import/export, search highlights, and renderers. Manual review found no confirmed app-chrome color leak in this set. Do not replace user-authored content colors with app surface tokens.

The adaptive-layout script exits on platform/capability checks such as web storage, native file access, and desktop title-bar behavior. These do not select layout geometry. The scan found no `MediaQuery.of(context).size`/inset layout reads or forced-orientation calls. Three `FittedBox` uses scale video or 3D previews, not user-facing labels. The font-bundling check passed: Inter is bundled, and no `google_fonts` runtime fetch or banned font variation was found.

A separate review of shared primitives found a hard-coded 16 px compact dialog heading. It now reads `AppTypography.compactSectionHeadingSize`; the 16 px value is recorded in `tokens.json` and `MASTER.md` alongside the 17 px regular section heading.

## Positive findings

- `AppTokens` is a `ThemeExtension`; spacing, radii, control sizes, icon sizes, motion, and common surfaces have shared sources. Blueprint remains the default and logo-led palette.
- The interface has compact shared primitives, route-aware status placement, reduced-motion behavior, and responsive panel controls while preserving the canvas engine and product state.
- Focused regression coverage now exercises small and wide layouts, 200% text in selected lists, keyboard activation, lock visibility, panel motion, retry/dismiss states, and local persistence failure.

## Current-session implementation and validation

- `AppMotion.durationFor` and `AppPageTransitionsBuilder` now read `MediaQuery.disableAnimationsOf(context)` instead of subscribing to the complete `MediaQuery`; the reduced-motion end state is unchanged.
- Compact dialog headings now use a named `AppTypography` token mirrored in the JSON and Markdown design-system sources; the design-system contract test asserts both compact and regular heading sizes.
- Notes context sections and the folder/scope organization panel now use shared section headers, dividers, badges, select, menu, dialog, and button primitives. The focused context/workspace suites pass (16 tests), including 200% text scaling and folder organization flows.
- The current source index contains 122 ellipsis locations across 58 files; the earlier 138-entry index was stale, and this index has been regenerated from `lib/`. Two PDF sidebar labels now wrap at narrow widths and large text scales.
- Mermaid preview diagnostics and chart touch labels now expose their full values in dedicated semantics nodes while retaining their compact visual line limits. Focused Mermaid and chart suites passed 19 tests.
- The asset catalog upload-failure summary now has a full-detail tooltip; its widget regression passes with a long failure message.
- The font-bundling scan passed.
- `flutter analyze --no-pub` passed with no issues.
- `dart format --output=none --set-exit-if-changed lib test tool` passed for 1,049 files with no changes.
- Full `flutter test --no-pub --coverage` passed: 2,924 passed, 7 skipped by environment guards.
- `python tool/check_markdown_links.py AGENTS.md`, `python -m unittest tool.test_check_markdown_links` (3 tests), and `git diff --check` passed. Git reported existing LF-to-CRLF notices on modified files.
- The latest release web build passed with empty `SUPABASE_URL` and `SUPABASE_ANON_KEY` defines. Browser review of the Canvas shell at 1,440×900 and 390×844 showed the Inspector and Layers panel handoff; the browser reported zero errors/warnings and no Supabase requests. This verifies one Canvas panel state, not the full route matrix. Docker was unavailable for local authenticated QA, so no authenticated/live backend was exercised.

Validation refresh on 2026-11-27: formatting passed for 1,043 files with no changes, `flutter analyze` found no issues, and the complete Flutter suite passed with 2,868 tests and 7 environment-guarded skips. The worker suite passed all 16 tests at 67% coverage; Markdown link checks passed. The latest 1,440×900 screenshot places the cloud notice below the Canvas toolbar without covering the AI panel controls. Browser checks at 929×925 and 390×844 reported zero errors/warnings and no Supabase requests. Authenticated route and physical-device coverage remain partial.

## Open work

1. Keep the 125-occurrence ellipsis index current as source changes. Candidate-level review is complete: compact dynamic labels retain a full-value tooltip or semantic value, while bounded authored previews and chart/media/canvas labels have a detail or edit path where needed.
2. Finish source-to-fixture checks for the additional UI sources listed in `docs/creative-studio-ui-inventory.md`; inventory entries alone do not prove host geometry. Canvas and Inspector Document Editor launch/save/return paths now have a local host fixture.
3. Reconcile HomeScreen's auto-onboarding host with the production route table: `HomeScreen` is not mounted by GoRouter and `/library` redirects to Guest Canvas. Preserve the existing route behavior until that product boundary is resolved; continue route-host visual review where local fixtures permit it and keep authenticated/live service paths isolated from production.
4. Run screen-reader and switch-access checks on real target hardware before making device-level accessibility claims.
5. Verify `web/viewport_zoom.js` on target touch hardware: browser magnification and Canvas pointer/drag must both work before downgrading the P1 finding. Keep the mitigation app-owned and coordinate an upstream option if the engine behavior changes.

**Questions skipped:** the target user and visual system are already specified; no additional choice blocks this implementation pass.

## Document Editor host and compact actions follow-up - 2026-11-27

Local host fixtures now cover opening Document Editor by double-clicking a Canvas document and by using the Inspector action. Both flows edit and save the title to the original node, then return to their caller. The host pass exposed the desktop 1280 px header placing Save & Close outside the visible action area. Document Editor now uses the shared compact action menu below 1600 px, keeps Back/Save/Save & Close inline, and groups page, theme, and export actions under a feature-labeled menu. This preserves callbacks and document data.

The host and responsive Document Editor suites now pass 9 tests. A 320×360 fixture at 200% text scale exposed and verifies a 5.6 px Paper Settings overflow fix: orientation options reflow to a full-width row when the available space is constrained. Canvas top-bar regressions passed 64 tests, including the existing compact-menu motion and accessibility coverage. Full validation passed: `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,048 files with no changes; `flutter test --no-pub --coverage` passed 2,913 tests with 7 environment-guarded skips; and the worker suite passed 16 tests at 67% coverage. Markdown links passed for four documents and the checker tests passed 3/3. This closes the Document Editor host gap, one compact-header reachability issue, and the constrained Paper Settings layout case only; the remaining source-to-host matrix, browser magnification, truncation review, and physical accessibility checks remain open. Overall status remains **NOT signed off**.

## Follow-up - 2026-11-27

The Canvas-to-Mermaid source editor now has a direct compact-host regression. It verifies dialog bounds and local source persistence at 390x844. Full-value hover tooltips were added to compact Workspace Canvas/Note labels and Board History title/checkpoint metadata; their compact geometry remains unchanged. The focused Canvas top-bar, Workspace panel, and Mermaid host suites passed (74 total). These checks close selected host/truncation cases only. The full 130-location truncation classification, authenticated route review, and device accessibility review remain open.

### Notes Canvas label follow-up — 2026-11-27

Notes Canvas note-card titles and IDs now expose complete values through tooltips while retaining the compact card geometry and existing Open note action. The body remains a bounded content excerpt; the full note is available after opening it. The focused Notes Canvas screen suite passed 3/3.

The source index is refreshed to match only `TextOverflow.ellipsis`: 130 locations across 60 Dart files. This count is a review queue, not a defect count. The latest full analyzer reported no issues; formatting checked 1,044 Dart files with no changes; and the full Flutter suite passed 2,880 tests with 7 environment-guarded skips. This tooltip-only change was not visually rerun in a browser. The broader route/state/theme/direction/text-scale/motion matrix and physical-device accessibility review remain open; the overall status remains **NOT signed off**.

### Map and Drawing Studio label follow-up — 2026-11-27

Map preview location names and map-search result names now expose their complete values through tooltips. The Drawing Studio preset summary does the same while retaining its compact bounds and existing behavior. Focused map and Drawing Studio suites passed 27 tests.

The current source index remains 130 `TextOverflow.ellipsis` occurrences in 60 Dart files. The latest `flutter analyze --no-pub` run was clean, formatting checked 1,044 Dart files with no changes, and the full Flutter suite passed 2,881 tests with 7 environment-guarded skips. A release web build using empty Supabase defines passed. Isolated Chrome rendered Canvas at 1,440×900 and emulated 390×844; both had no console errors/warnings or backend requests. The web accessibility snapshot still exposes Flutter's placeholder rather than the app semantics tree. Authenticated route and panel-state coverage, the full preference matrix, and physical-device assistive technology remain open. Status stays **NOT signed off**.

### Bounded Canvas and model-preview labels — 2026-11-27

Frame preset names, variant names, vector-path action names/descriptions, 3D model names, and retry text now expose their complete values through tooltips while keeping the compact preview layout. Selection, insertion, retry, and canvas behaviors remain unchanged. The focused frame, variant, vector-path, and Model3D suites passed 26 tests. Full validation passed: repository format check covered 1,044 Dart files with no changes; `flutter analyze --no-pub` found no issues; `flutter test --no-pub --coverage` passed 2,881 tests with 7 environment-guarded skips; worker tests passed 16/16 at 67% coverage; Markdown link checks, their 3 unit tests, and `git diff --check` passed. The release web build passed in 87.0 seconds with empty Supabase defines and a successful Wasm dry run. Isolated Chrome screenshots at 1,440x900 and 390x844 showed the local Canvas shell with no console errors or Supabase requests; Chrome reported the existing `Intl.v8BreakIterator` deprecation and Wasm storage fallback. Its accessibility snapshot still exposes Flutter's placeholder, not the application semantics tree. The authenticated route and physical-device review remains open.

### Auth route and field semantics follow-up - 2026-11-27

- Added Email and Password semantic-label regression coverage plus full-value template-card name/category tooltips in test/features/auth/auth_screen_test.dart; the focused Auth suite passed 19/19 and formatting and focused analysis passed.
- Isolated Chrome review covered /auth at 390 x 844 and 1,440 x 900. Layout stayed in bounds and the template carousel remained available; no console error or Supabase request appeared.
- Light color-scheme emulation still rendered dark, consistent with the app persisted theme preference. Light-theme verification remains open until verified after resetting the app preference.
- Chrome accessibility snapshot showed Flutter web placeholder, not the app semantics tree. Physical screen-reader and switch-access checks remain open; authenticated route and preference-matrix coverage also remain open.
- Overall verdict remains NOT signed off.

### Template picker description access follow-up - 2026-11-27

- Template picker cards now expose the complete description through a tooltip and the card semantics label; the bounded three-line visual preview, layout, and select action remain unchanged. The focused dialog suite passed 5/5.
- Auth semantic/tooltips regressions passed 19/19, the focused template-picker suite passed 5/5, and the full Flutter suite after both changes passed 2,884 tests with 7 environment-guarded skips.
- Full analyzer and repository formatting passed after both changes; the formatter checked 1,044 Dart files with no changes.
- Release web build after both tooltip/semantics changes passed in 80.8 seconds with empty Supabase URL/key defines. Isolated Chrome reviewed 1,440 x 900 and 390 x 844, plus the empty Canvas root at 929 x 720, with zero console errors/warnings or Supabase requests. Flutter accessibility placeholder remained outside the viewport, so the live app semantics tree could not be inspected. Authenticated routes, preference combinations, browser magnification, and target-device assistive technology remain open. Overall verdict remains NOT signed off.

### Ellipsis candidate classification sample - 2026-11-27

- Diagram shape names already have full-value tooltips and button semantics; Presentation slide titles expose both position and title through tooltips; Prototype interaction IDs and trigger/action labels expose full values through tooltips. Their bounded text is a compact visual treatment, not a confirmed lost-value defect.
- Line/bar chart bottom-axis labels could truncate a long authored category without a hover path. They now expose the full category through a `Tooltip` while retaining the same single-line axis layout. The chart widget suite passed 10/10, and scoped analysis and formatting passed.
- Chart palette entries expose complete labels through tooltips and semantics, like the diagram shape palette. Their bounded labels are a compact visual treatment with a full-value path.
- Chart titles and series legend names also expose full values through tooltips. The loading/fallback captions are short fixed status copy, and the two-line chart-touch label is a transient data readout rather than a persistent object name.
- The source index remains 130 occurrences in 60 Dart files. This is a partial source classification sample; the full occurrence-by-occurrence review remains open. Overall verdict remains NOT signed off.

### Spacing token follow-up - 2026-11-27

- Notes Workspace, Templates, History, Notes Canvas and PDF viewer app-owned insets now use `AppSpacing`; Notes Canvas note/text cards use the 8 px `AppSpacing.md` inset with a focused fixture.
- Document Editor Save actions and the save-status gap now use the 8 px and 6 px tokens. Checklist task rows and badges now follow the shared 2–8 px scale; widget fixtures assert those rendered insets.
- Notes Canvas (3), PDF viewer (10), Document Editor responsive (6), and Table/Todo responsive (4) suites pass for the affected surfaces. Scoped formatting and analysis pass. This is a targeted spacing pass, not a full route or visual audit sign-off.

### Compact flyout and panel overlap follow-up - 2026-11-27

- `CanvasToolbar` now dismisses an open category flyout when a compact panel begins covering its canvas area. The compact panel state remains open; desktop rails do not trigger the dismissal.
- The Canvas top-bar regression passes with the full suite (64 tests). It opens Shapes & Links beside Inspector, changes from 1,440x900 to 390x844, then verifies the flyout is gone and Inspector remains visible.
- Full Flutter validation passed: analyzer clean, format check unchanged across 1,044 Dart files, and 2,886 tests passed with 7 environment-guarded skips. Markdown checks passed. Release web build and Wasm dry run passed with empty Supabase defines.
- Release Chrome screenshots at 1,440x900 and 390x844 show the local empty Canvas shell. Browser console reported zero errors/warnings; no Supabase request was made. The accessibility snapshot still exposes Flutter's placeholder rather than the app semantics tree. The screenshot pass did not cover authenticated states or the complete route/theme/direction/text-scale/motion matrix.
- Overall UI review remains NOT signed off; the full inventory and physical-device screen-reader/switch-access coverage remain open.

### Capture Inbox full-text access follow-up - 2026-11-27

- Capture rows now expose `View full text` from their existing overflow menu when a text payload is present, including soft-deleted captures. The action opens a bounded, scrollable `UiDialog` with selectable text. The two-line preview remains compact.
- The focused Capture Inbox suite passed 10/10. A 320x568 fixture checks that the entire stored payload appears, remains selectable, and scrolls within the dialog viewport.
- The final full Flutter suite passed 2,887 tests with 7 environment-guarded skips; `flutter analyze --no-pub` reported no issues and repository formatting checked 1,044 Dart files with no changes. Release web build and Wasm dry run passed with empty Supabase defines.
- Release browser review at 1,440x900 and 390x844 rendered the local empty Canvas shell with zero console errors/warnings and no Supabase requests. The browser snapshot still did not expose the application semantics tree. The Capture Inbox dialog itself is verified by the widget fixture, not by the browser review.
- Route/theme/direction/text-scale/motion coverage and real-device screen-reader/switch-access review remain incomplete. Overall verdict remains NOT signed off.

### Compact editor icon language follow-up - 2026-11-27

- Removed emoji as app-owned controls from Table/Todo hints and metadata plus Inspector I/O, priority, edge-direction, and rich-text link controls. Material icons now represent link, reorder, date, and assignee actions; selector choices use short text. The `MASTER.md` icon rule is retained without changing document payloads or the canvas painter.
- Checklist date/assignee values remain available in tooltip/semantics; focused Inspector and responsive Table/Todo tests passed 39/39.
- Full Flutter validation passed: `flutter analyze --no-pub` was clean, formatting checked 1,044 Dart files with no changes, `flutter test --no-pub --coverage` passed 2,887 tests with 7 environment-guarded skips, and the release Web build/Wasm dry run succeeded with empty Supabase defines.
- The source index was regenerated after this batch and now lists 131 `TextOverflow.ellipsis` locations across 61 files. The additional candidate is the bounded checklist metadata tag; its tooltip preserves the complete date or assignee value. A contextual check confirmed the Backend Settings connection banner has no line cap and exposes its full message through the live-region label; it can wrap within its `Expanded` row. This does not close the occurrence-by-occurrence review.
- Isolated Chrome reviewed the release Web Canvas shell at 1,440×900 and 390×844. Both stayed within the viewport with no console errors/warnings or Supabase requests. The accessibility snapshot still showed Flutter's placeholder; Chrome also reported the existing Wasm storage fallback and deprecated-feature issue. This shell review does not cover authenticated panel states.
- The local QA script started Supabase, but its Flutter runner could not bind port 20131 because a pre-existing Python static server already owned it; that build server was left untouched. No account was created or authenticated flow run. The local Supabase stack was stopped afterward.
- Theme/direction/text-scale/reduced-motion combinations, browser zoom, authenticated route/panel states, and physical-device screen reader/switch access remain open. Overall verdict remains NOT signed off.

### QA port and compact spacing token follow-up - 2026-11-27

The local QA launcher’s port preflight was verified with 20131 occupied; it exited before starting Supabase. The 20134 alternative started the local stack without resetting its database and served the Flutter Canvas shell. Isolated Chrome review at 1,440×900 and the browser’s minimum 500×844 resize stayed in bounds and made no Supabase requests. The debug console showed the Flutter viewport-tag replacement warning and existing Wasm/deprecation notices, with no runtime error. No account or auth state was created; the app server and local stack were stopped, and the existing 20131 process was left untouched.

App-owned spacing in Notes Properties, Table, Inspector, Layers visibility controls, document tabs, workspace rows, video captions, and the AI policy dialog now uses AppSpacing. Values already on the scale are preserved; the 5 px and 10 px tab/workspace gaps now use the closest compact 4 px and 8 px tokens. Seven focused widget suites passed for the changed hosts, scoped analysis found no issues in the seven changed Dart files, and formatting reported no changes. The current overflow index remains 131 locations across 61 files. This token cleanup does not close the full source/fixture or route/state review; the overall audit remains NOT signed off.

### Home template picker host follow-up - 2026-11-27

Added a HomeScreen-level 320×568 fixture for the TemplatePickerDialog launch. It verifies dialog containment, starter-template visibility, Cancel, and return to the project library without selecting a template or creating/opening a project. The full home_screen_test.dart suite passed 21 tests; scoped analysis and formatting passed. The source inventory now records this host coverage while retaining the uncovered Home wizard and Canvas saved-template caller paths. Overall audit remains NOT signed off.

### Notes target and compact spacing follow-up - 2026-11-27

The Notes Markdown toolbar was constrained to 42 px despite the 44 px minimum hit-target token. It now uses AppControlSize.minimumHitTarget; the Notes editor fixture measures the Bold IconButton and verifies both dimensions meet the token while preserving selection formatting and save behavior. Matching raw 12/8/6 px spacing values in the workspace Note-scope dialog, Todo editor, and Canvas Workspace active row now use AppSpacing. Notes editor, Notes workspace, responsive Table/Todo, and Workspace panel suites passed. The Workspace panel fixture now separates its 264×320 and 320×480 auth cases so each local Drift database closes before the next; the suite passes without its former duplicate-database warning. Repository-wide flutter analyze --no-pub found no issues; formatting passed for the six changed Dart targets. The overall audit remains NOT signed off.

### Compact preview full-value access - 2026-11-27

- Mermaid validation footer diagnostics, media artifact URLs/paths, column-card descriptions, and paper preset descriptions now expose their complete values without changing compact geometry. Paper preset descriptions also appear in the card's screen-reader label.
- Their focused suites passed 17 tests. Full Flutter analysis and formatting passed; the full test suite passed 2,891 tests with 7 environment-guarded skips.
- The current index remains 131 occurrences across 61 Dart files. This batch classifies three dynamic values only; the remaining index still requires occurrence-level review. No new browser/device sweep was run, and the overall verdict remains **NOT signed off**.

### Meeting RTL and large-text fixture - 2026-11-27

- A direct `MeetingScreen` fixture now exercises a 320-by-568 viewport with RTL direction and 200% text scaling. It verifies toolbar bounds, participant-panel opening and bounds, and does not start a live session.
- All 12 tests in `meeting_widgets_test.dart` passed. The fixture is not evidence for the authenticated production route, browser rendering, or physical assistive technology.
- The follow-up's later full validation (after the Home popover correction below) passed repository-wide analysis, formatting (1,044 Dart files; no changes), and the Flutter suite (2,893 passed, 7 environment-guarded skips). Overall verdict remains **NOT signed off**.

### Home help popover at large text - 2026-11-27

- The Home Workspace help popover could place its Resume guide action outside a 320-by-480 viewport at 200% text scale. A direct RTL fixture measured the action at y=835 and captured the failure.
- Added a bounded vertical scroll viewport sized from the existing responsive helper and token spacing, plus a private scroll controller. This keeps the Home help action reachable and prevents the menu and onboarding dialog from sharing a primary scroll position.
- The focused Home library widget suite passed 7/7. Full validation then passed: repository analyzer clean; format checked 1,044 Dart files with no changes; Flutter suite 2,893 passed with 7 environment-guarded skips; worker suite 16/16 at 67% coverage; Markdown unit tests 3/3 and local links checked in the three audit documents. The text-overflow index matches all 131 occurrences across 61 Dart files.
- No new browser/device visual review was collected for this batch. The production authenticated Home route, full theme/direction/text-scale/reduced-motion combinations, browser magnification, the remaining ellipsis review, and physical screen-reader/switch-access checks remain open. Overall verdict remains **NOT signed off**.

### Representative Canvas shell visual pass - 2026-11-27

The already-served local Canvas shell was reviewed at [1440x900](varian_ui_canvas_qa_2026-11-27_desktop.png) and [390x844](varian_ui_canvas_qa_2026-11-27.png), both at DPR 1. This view is the unauthenticated local-only Canvas shell; it does not render Home's Workspace help popover or authenticated project states. Browser console reported 0 errors and 0 warnings. Network inspection found no Supabase requests. One informational log reports Flutter Web's Wasm storage fallback. The browser accessibility snapshot exposed only Flutter's off-screen "Enable accessibility" placeholder, so application semantics could not be reviewed in Chrome.

| Area | Score | Visible evidence and limit |
| --- | --- | --- |
| Hierarchy | 3/5 | Empty canvas is the dominant work area; document identity and primary tools remain on the edge rails. No object-selected state was shown. |
| Typography | 3/5 | Compact toolbar labels use a consistent sans-serif treatment at both sizes; this pass does not cover larger system text settings. |
| Color | 4/5 | Blueprint navy surface carries the interface and lavender marks the active tool; no gradients or glass panels appear. |
| Spacing | 3/5 | Tool controls stay anchored to the canvas edges on narrow and desktop viewports; the local-service status notice consumes visible canvas area. |
| States | Not checked | The view shows an empty canvas and a local-only service notice. Hover, keyboard focus, loading, error recovery, and long-content states were not inspected here. |
| Accessibility | Not checked | Browser semantics were unavailable. Focus order, screen-reader output, and switch access need authenticated app or device review. |
| Copy | 3/5 | The notice states that cloud services are unconfigured and local projects remain available; the rest of this empty-canvas screen has little guidance. |

No banned default was observed in these two screenshots. The highest-impact issue found in the companion large-text fixture was the Home Help popover action outside the viewport; its scrollable bounded layout is implemented and locally tested. This screenshot pass does not sign off the overall UI audit.

## Source audit continuation - 2026-11-27

The blueprint paper finish now reads its highlight and shade colors through the shared `AppTokens` snapshot. Opacity values remain in `AppOpacity` and match `MASTER.md` and `tokens.json`. Both the grid painter and minimap use the same snapshot. The rendered values are unchanged from the prior pass.

Regression coverage verifies `AppTokens.copyWith`, color interpolation, the AppTokens-to-painter mapping, compile-time-safe light/dark painter fallbacks, and repainting when texture tokens change. The focused design-system suite passed 52/52; formatting and `flutter analyze` passed; the full Flutter suite passed 2,895 tests with 7 environment-guarded skips. Worker coverage passed at 67%, and Markdown checks passed.

The overall review remains **NOT signed off**. Authenticated routes, full theme/direction/large-text/reduced-motion coverage, the remaining occurrence-by-occurrence truncation review, and physical-device screen-reader/switch-access checks are still open.

### Release Web visual evidence - 2026-11-27

The release web build passed with empty Supabase URL/key defines and a successful Wasm dry run. Local Chrome captures at [390x844](varian_ui_release_review_2026-11-27_compact.png) and [1440x900](varian_ui_release_review_2026-11-27_desktop.png) show the unauthenticated empty Canvas shell. The status notice remains separate from the bottom tool rail; console results were 0 errors and 0 warnings. The browser requested Flutter CanvasKit from `gstatic` and local assets, with no Supabase request. Flutter Web's semantics snapshot still exposed only the `Enable accessibility` placeholder. This does not cover authenticated routes, selected-object/tool-panel states, or physical assistive technology; the audit remains **NOT signed off**.

### Local authenticated editor walkthrough - 2026-11-27

The local Auth UI accepted a disposable signup through `POST /auth/v1/signup` (HTTP 200) and returned to the Canvas route. The session reported an already-confirmed email, and the Mailpit inbox had zero messages, so this run did not validate confirmation-email delivery. No production service was contacted.

Workspace → Create Canvas opened a sample project route. A rectangle created from the Shapes toolbar appeared in Object Tree and Inspector, and autosave status changed to `LOCAL SAVED`. Locking the row kept it visible with a yellow lock marker; the Unlock action remained available. Inspector scrolling reached Stroke controls. The browser console reported zero errors. Captures: [local project](varian_ui_local_authenticated_project_2026-11-27.png) and [selected locked object with panels](varian_ui_authenticated_object_2026-11-27.png).

The canvas displayed `COLLAB OFF · 0`; this run confirms only local persistence and panel behavior, not cloud sync or collaboration. Flutter Web still exposed only the off-screen `Enable accessibility` placeholder. Auth email delivery, cloud sync/collaboration, the complete route and interaction-state matrix, remaining truncation review, and physical assistive-technology checks remain open. Overall audit remains **NOT signed off**.

### Custom ACP executable wrapping - 2026-11-27

The custom ACP executable is rendered as a wrapping text value in the AI options panel. A 340 px widget fixture confirms the persisted custom provider/path is loaded and the complete path occupies multiple lines without a layout exception. The full-value display removes one ellipsis site; the regenerated source index contains 130 occurrences across 61 Dart files. This resolves one truncation candidate only. The remaining occurrence review and overall audit remain NOT signed off.

Validation for this follow-up: the complete Flutter suite passed 2,896 tests with 7 environment-guarded skips; `flutter analyze` found no issues; the formatter checked 1,044 Dart files with no changes; the AI Panel source suite passed 21/21; the worker suite passed 16/16 at 67% coverage. Markdown link and checker tests passed. Overall status remains NOT signed off.

### Auth template showcase fixture - 2026-11-27

Added direct widget coverage for the standalone authentication template showcase. At 320×480 the fixture scrolls to Flowchart, verifies its visible bounds and selected/button semantics; a 200% RTL fixture checks the compact height and no layout exception. The focused suite passed 2/2 and the source-to-fixture inventory was updated. Browser/device review and the overall audit remain NOT signed off.

### Home template wizard host fixture - 2026-11-27

The compact HomeScreen fixture now covers the full picker-to-Advanced-wizard launch at 320×568, checks both dialog bounds, cancels without creating a project, and confirms return to Home. The targeted host case passed and the inventory was updated. Template selection/project creation and Canvas saved-template caller coverage remain open; overall status remains NOT signed off.

### Canvas saved-template host fixture - 2026-11-27

The new local Canvas host fixture stores a personal template in SharedPreferences, opens the saved-template picker from the canvas context menu, checks the dialog bounds and item, then inserts the template and verifies document nodes. The focused test passed 1/1 with no production services. Canvas Save Selection as Template caller composition and Home template project creation remain open; overall status remains NOT signed off.

### Canvas template save caller follow-up - 2026-11-27

The Canvas host suite now also opens `ProjectTemplateSaveDialog` from Settings for a selected local node, saves it, and verifies the persisted template contains that node ID. Both Canvas save and insert caller paths use fixture-local storage; no project/backend service is invoked. Home starter-template project creation and physical-device review remain open.

### Route inventory reconciliation and validation refresh - 2026-11-27

The production router maps `/` to `GuestCanvasRouteScreen`. `HomeScreen` has direct widget tests but no production-router reference in app-owned source; the UI inventory now labels it as fixture-only. This documents the current navigation surface without adding or changing routes.

Latest validation passed: `flutter analyze` reported no issues; the formatter checked 1,046 Dart files with no changes; the full Flutter suite passed 2,900 tests with 7 environment-guarded skips; the worker suite passed 16/16 at 67% coverage; Markdown links passed for four documents and link-checker tests passed 3/3. `git diff --check` passed for tracked changes, and a direct trailing-whitespace scan passed for the three untracked audit documents.

No new browser/device screenshots were captured in this validation pass. Existing browser evidence covers the local Canvas shell and one authenticated object/Inspector walkthrough. The full route, theme, direction, large-text, and reduced-motion matrix, the remaining 130 truncation candidates, browser magnification, and physical screen-reader/switch-access checks remain open. Overall status remains **NOT signed off**.

### Large-text table formula guidance - 2026-11-27

The table editor no longer ellipsizes its formula syntax help. A 320×480 fixture at 200% text scale scrolls the wrapped guidance into view, verifies its bounds remain inside the dialog, and checks for layout exceptions. The focused responsive node-editor suite passed 5/5 and scoped analysis passed. A source-context sweep distinguished bounded authored-content/chart previews from compact control and status labels; the index is a review queue, not a defect count. A source parity check matched all 129 indexed `TextOverflow.ellipsis` locations across 60 files. Full validation then passed: `flutter analyze` found no issues, formatting checked 1,046 Dart files with no changes, and the full Flutter suite passed 2,901 tests with 7 environment-guarded skips. Markdown and worker checks are recorded in the progress log. The remaining source candidates still need rendered confirmation at the full route and text-scale matrix; the overall audit stays **NOT signed off**.


### UiSwitch semantics consolidation - 2026-11-27

The Settings accessibility semantics review exposed a shared primitive defect: visible switch text and the switch state were emitted as separate semantics nodes. Inspector rows also contained unlabeled `UiSwitch` controls because their visible text lived outside the primitive. This was a confirmed accessibility-floor issue.

`UiSwitch` now emits a single named node with hint, enabled state, toggled state, and tap action. Its visual descendants are excluded from semantics so the same label and control are not announced twice; pointer activation on the label and keyboard interaction on the switch remain available. Text labels are derived from `Text` when no explicit semantic label exists. Inspector, component, annotation, backend, and table rows now provide stable labels where their text is a sibling.

The widget regressions verify one labeled non-button node, its initial and changed toggled state, direct semantics activation, label tapping, and sibling-label de-duplication. The focused Settings, Inspector, component-editor, annotation-pin, table, and primitive suites passed 61 tests. Full validation passed: `flutter analyze --no-pub` reported no issues; format checked 1,047 Dart files with no changes; `flutter test --no-pub --coverage` passed 2,903 tests with 7 environment-guarded skips; the isolated worker suite passed 16 tests at 67% coverage; Markdown links and checker tests passed.

This does not establish physical screen-reader or Switch Access conformance. The full route/theme/direction/text-scale/reduced-motion sweep and device review remain incomplete. Overall audit remains **NOT signed off**.

### Settings Accessibility route semantics - 2026-11-27

The Settings Accessibility route was rendered locally at 1440×960 with empty Supabase URL/key defines. Its six controls fit inside the visible surface, and the local-services status notice does not overlap the settings panel. The browser snapshot exposed Flutter Web's `Enable accessibility` placeholder instead of the application semantics tree, so this pass does not establish browser-tree behavior.

Added a route-level widget regression in `test/features/settings_screen_test.dart`: each option must have one visible label and one enabled semantic toggle node with a tap action. The focused test passed 1/1. `UiSwitch` primitive tests continue to cover toggled-state updates and direct semantic activation. Physical screen-reader and Switch Access checks, authenticated route states, and the full preference matrix remain open; overall audit remains **NOT signed off**.

Final validation after this regression: `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,047 files with no changes; `flutter test --no-pub --coverage` passed 2,904 tests with 7 environment-guarded skips.

### Backend connection status — 2026-11-27

A compact Home fixture now exercises the long backend-connection validation message at 320×640. The status banner wraps the full message and exposes its update through a live region. The isolated invalid-URL fixture makes no external request. The Home widget suite passed 8 tests; analyzer passed; formatting checked all 1,047 Dart files with no changes. The generated source queue now matches 128 ellipsis locations across 59 Dart files. Overall sign-off remains open pending route/state coverage, the full accessibility-preference matrix, browser magnification, and physical assistive-technology review.

### Live semantics and compact AI controls - 2026-11-27

An isolated local Flutter Web review at 929×925 enabled the application semantics tree. The AI panel's model, design-mode, and context selectors measured 23 px high, below the compact 28 px control token. They now enforce `AppControlSize.extraSmall`; live measurements after the change were 185×28, 70×28, and 81×28. The bootstrap notice also repeated its sentence in the live-region label. It now inherits one label from its visible `Text` child, with a regression for the single announcement and live-region flag. The updated AI panel screenshot is [varian-ai-panel-post-fix-2026-11-27.png](../artifacts/varian-ai-panel-post-fix-2026-11-27.png).

The cloud notice remained separate from the AI panel and tool rail. Browser review found zero console errors, one Flutter Web viewport-replacement warning, and no Supabase requests; Flutter CanvasKit was fetched from `gstatic` and the app assets were local. Focused bootstrap and AI suites passed 37 tests, analyzer was clean, and the full Flutter suite passed 2,905 tests with 7 environment-guarded skips. Repository formatting checked 1,047 Dart files with no changes. The Python 3.12 worker suite passed 16/16 at 67% coverage; Markdown links passed for four documents, checker tests passed 3/3, and diff/whitespace checks passed. The deterministic state matrix passed 60 tests on each of VM, Chrome, and Windows; the [matrix report](../output/state-matrix/20261127T043212Z/matrix.md) keeps iOS codec, real video encoding, and production collaboration gates explicit. The browser and QA server were closed. These checks do not cover every authenticated route, preference combination, browser magnification, remaining truncation candidate, or physical screen-reader/Switch Access path. Overall audit remains **NOT signed off**.


### Final validation refresh — 2026-11-27

After the Home backend status regression, `flutter analyze --no-pub` reported no issues; formatting checked 1,047 Dart files with no changes; the complete Flutter suite passed 2,905 tests with 7 environment-guarded skips. The isolated Python 3.12 worker suite passed 16/16 at 67% coverage. Markdown links passed for all three audit documents, the Markdown checker tests passed 3/3, and whitespace/diff checks passed. The source queue currently matches 128 ellipsis occurrences across 59 Dart files. Overall status remains **NOT signed off** pending route/state and accessibility-matrix review, browser magnification, and physical assistive-technology checks.

### AI and Canvas label-access follow-up — 2026-11-27

The AI Assistant provider picker now includes its full selected model name in the tooltip while keeping the displayed control compact. Canvas precision guide labels also retain full-value access through tooltips when their one-line rows clip. Local regressions cover both long values without changing provider selection or guide data.

The focused AI and Canvas precision suites passed 26 tests. Final validation passed: Flutter analyzer clean; 2,907 Flutter tests passed with 7 environment-guarded codec skips; formatter checked 1,047 Dart files; Python 3.12 worker suite passed 16/16 at 67% coverage; Markdown links and checker tests passed; source queue remains 128 occurrences across 59 files. Browser magnification, remaining occurrence-by-occurrence classification, full route/preference matrices, and physical assistive-technology review remain open. Overall status remains **NOT signed off**.

### Notes Import and current release review — 2026-11-27

The Notes Import dialog has a direct 320×480, 200%-text-scale fixture for preview scrolling and footer reachability; its focused suite passed 3/3. Full current validation passed: `flutter analyze` reported no issues, repository formatting checked 1,047 Dart files without changes, and Flutter tests passed 2,908 with 7 environment-guarded skips. The Python 3.12 worker suite passed 16/16 at 67% coverage; Markdown links and checker tests (3/3) passed.

A release web build using empty Supabase URL/key defines succeeded, including its Wasm dry run. Isolated Chrome review rendered the local guest Canvas at 1,440×900 and 390×844, and opened the Layers/Object Tree panel, empty Inspector state, and AI prompt panel. No app console errors or Supabase requests were recorded. The browser did log Flutter's Wasm storage fallback and one deprecated-feature notice. This review does not cover authenticated/live routes, all preference combinations, browser magnification, physical assistive technology, or all 128 current ellipsis candidates. Overall status remains **NOT signed off**.



## Compact Column Card editor follow-up - 2026-11-27

The responsive Column Card editor now shows its complete WIP summary at 320x480 and keeps filter controls in a horizontally scrollable compact row. Its focused suite passed 4/4. The source index was regenerated and reconciled: 127 TextOverflow.ellipsis occurrences across 59 Dart files. This count is a review queue, not a defect count. The subsequent full Flutter suite passed 2,909 tests with 7 environment-guarded skips; overall audit remains **NOT signed off**.


## Validation refresh - 2026-11-27

`flutter analyze --no-pub` reported no issues; formatting checked 1,047 Dart files with no changes; `flutter test --no-pub --coverage` passed 2,909 tests with 7 environment-guarded skips. The repository `.venv` Python 3.12.13 worker suite passed 16/16 at 67% coverage. Markdown links passed for four documents, checker tests passed 3/3, and tracked diff plus audit-document whitespace checks passed. The source index matches 127 current occurrences across 59 Dart files.

The release web review covers the local Canvas shell and selected panel states; it does not cover browser magnification, all authenticated route/state and preference combinations, every ellipsis candidate, or physical screen-reader/Switch Access behavior. Overall audit remains **NOT signed off**.

## Column Card metadata reflow and semantics - 2026-11-27

Long assignee names and tags now wrap in the compact Column Card editor. Due date, assignee, and tag values expose descriptive semantics labels, with decorative icons and text excluded from duplicate announcements. A 320x480 widget fixture verifies wrapping, full semantic labels, and no layout exception; the responsive suite passed 5/5 and `flutter analyze --no-pub` was clean. The source index matches 127 current `TextOverflow.ellipsis` locations across 59 files. The remaining source candidates, full route/preference matrix, browser magnification, and physical accessibility review remain open; overall status remains **NOT signed off**.

## Full validation after metadata accessibility update - 2026-11-27

flutter analyze --no-pub reported no issues. Repository formatting checked 1,047 Dart files with no changes. The full Flutter suite passed 2,910 tests with 7 environment-guarded skips. Column Card responsive tests passed 5/5; localization tests passed 1/1. The Python 3.12.13 worker suite passed 16/16 at 67% coverage, and Markdown link/checker tests passed.

The text-overflow index is reconciled to 127 occurrences across 59 Dart files, including 39 Canvas occurrences. Browser magnification, full route/state and preference review, the remaining candidate-by-candidate truncation assessment, and physical screen-reader/Switch Access validation remain open. Overall status remains NOT signed off.

## Viewport zoom mitigation validation - 2026-11-27

The release build now includes `web/viewport_zoom.js`, which removes Flutter Web's injected `maximum-scale=1.0` and `user-scalable=no` settings. Runtime metadata was observed as `width=device-width, initial-scale=1.0`. At 390×844, document width remained 390 px and the Inspector opened as an in-bounds bottom sheet; the browser console reported zero errors. This validates metadata handling and responsive rendering, not actual touch magnification or Canvas pointer/drag behavior. The P1 stays open until those are checked on target hardware.

Current validation: `flutter analyze --no-pub` found no issues; formatting checked 1,049 Dart files with no changes; `flutter test --no-pub --coverage` passed 2,914 tests with 7 environment-guarded skips; the release Web build and Wasm dry run succeeded; Markdown checks and their 3 tests passed. Screenshots are recorded in the progress log. Overall status remains **NOT signed off**.

## Compact Canvas flyout overlap - 2026-11-27

The compact More Tools flyout previously shared the same screen area as the zoom/minimap controls, which painted above it and could open the zoom menu when tapped. The Canvas stack now paints toolbar overlays above the minimap, and tool flyouts use the elevated opaque Blueprint surface token. Focus mode and inline editors remain above both layers. The toolbar dock keeps its existing translucent appearance.

Regression coverage verifies the overlapping zoom action stays inactive while the flyout is open, the Embed Media row remains selectable, and elevated `AppFloatingBar` surfaces use `AppTokens.panelElevated`. The 390x844 release screenshot ([More Tools overlay](../artifacts/varian-release-more-tools-overlay-2026-11-27.png)) shows the menu labels readable over the controls beneath it. The 120 focused design-system and Canvas toolbar tests passed. Final validation passed: analyzer clean; formatter checked 1,049 Dart files with no changes; all 2,918 Flutter tests passed with 7 environment-guarded skips; Python worker tests passed 16/16 at 67% coverage; release Web build and Wasm dry run succeeded; and Markdown link/checker tests passed.

This resolves the compact flyout stacking finding. The audit remains **NOT signed off**: authenticated routes and full preference combinations, the 127-occurrence ellipsis review queue, browser magnification/Canvas gestures on touch hardware, and physical screen-reader/Switch Access checks remain open.

### Command palette semantics and capture preview classification - 2026-11-27

The Canvas command palette keeps command titles and descriptions within its compact rows, with tooltips exposing the full visual text. Each command row now exposes the title as its semantic label and the full description as its semantic hint. A long-title/description regression checks both tooltips and the hint; the command palette and keyboard-selection suites passed 4 tests.

The Capture Inbox's two-line body is an authored-content excerpt. Its overflow menu provides “View full text”, which opens the full saved body in a scrollable, selectable dialog; the existing compact-viewport test verifies this path with 40 paragraphs at 320×568. The excerpt remains intentionally bounded, and no unbounded tooltip was added. This classification does not reduce the 127-location review queue. Overall audit remains **NOT signed off**.

### Command and comment accessibility refinements - 2026-11-27

The main Canvas and Quick Capture command lists now announce the visible command name as the semantic label. Full description and keyboard shortcut are separate semantic hints; disabled commands expose disabled state and no semantic tap action, and rows carry their visual order. The Quick Capture row excludes duplicate child announcements while retaining its pointer behavior and full visual tooltips. Regression coverage checks the semantic label and hint, plus existing selection behavior.

The New Comment composer no longer truncates its fixed heading and keyboard instruction. Both labels wrap at large text scale; a 240×480, 2× fixture verifies layout without overflow. Focused Canvas palette and collaboration suites passed 20 tests.

The source index still contains 127 locations across 59 files. Its refresh now recognizes valid Dart formatting where `TextOverflow` and `.ellipsis` are split across lines; the count is a source inventory, not a defect count. After this semantics/reflow pass, `flutter analyze --no-pub` found no issues, formatting checked 1,049 Dart files with no changes, and the full Flutter suite passed 2,919 tests with 7 environment-guarded skips. Markdown link checks passed for the audit documents and the checker suite passed 3/3. The audit remains **NOT signed off**.

## AI job capability label access - 2026-11-27

AI job history keeps capability labels compact and exposes the complete label in a tooltip when clipped. A widget regression seeds a completed `Text → Image (Configured Image Provider)` job and checks that the full text remains available. The focused AI panel suite passed 23/23.

Full validation passed: Flutter analysis found no issues; formatting checked 1,049 Dart files with no changes; the complete Flutter suite passed 2,920 tests with 7 environment-guarded skips; and the isolated Python worker suite passed 16/16 with 67% coverage. The current overflow index matches 127 occurrences across 59 Dart files. This is an inventory, not a confirmed-defect count. Overall audit remains **NOT signed off** pending full route/state and preference coverage, occurrence-level truncation classification, real touch-device magnification and Canvas gesture checks, and physical screen-reader/Switch Access review.

## Onboarding inventory reconciliation - 2026-11-27

The inventory previously said that Help → Resume onboarding lacked an interaction fixture. Current Home coverage already opens the Help popover, resumes onboarding, and checks the dialog and state at 320×480 with RTL and 200% text scale. The combined Help and Onboarding suites passed 11 tests. The inventory now reflects this evidence. Automatic first-run display remains uncovered because the production-host helper exits under Flutter tests; its auth-callback/dismissal conditions and the final Start behavior remain open. This corrects one evidence gap in the inventory but does not complete the route/state audit.

## Onboarding production-host audit - 2026-11-27

Current source confirms that GoRouter mounts Guest Canvas at `/`, redirects `/library` to `/`, and never mounts `HomeScreen`, where `_maybeShowOnboarding` lives. The Help → Resume path and standalone dialog fixtures are covered; automatic onboarding has no current router host. The local Help and dialog suites passed 11/11. An isolated headless Chrome fixture attempt did not emit a test result after three minutes and was stopped; the run is inconclusive, not a pass. This route/first-run gap remains open and no route behavior was changed.

## Auth template showcase heading reflow - 2026-11-27

The compact Auth template showcase heading no longer truncates to one line. Its container now grows with wrapped content while preserving the 94 px compact and 124 px regular minimums; the preview remains reachable below the full heading. A 320×480 RTL fixture at 200% text scale checks the full heading, visible bounds, and absence of layout exceptions. The initial wrap exposed an 8 px overflow, which the content-sized layout resolves. Auth screen plus showcase suites passed 21 tests; `flutter analyze --no-pub` found no issues and the repository formatter checked 1,049 Dart files with no changes. The source queue now matches 126 ellipsis locations across 59 Dart files. Overall audit remains **NOT signed off**.

### Design-token radius consistency and validation - 2026-11-27

- Cross-checked `MASTER.md`, `tokens.json`, and `theme.dart`: all define the dialog radius as 10 px. `AppTheme`, `UiDialog`, `showUiDialog`, and the shared bottom-sheet theme use `AppRadius.dialog`; there was no runtime token mismatch.
- Corrected two stale inventory notes that described the shared dialog radius as 12 px. Added an explicit 10 px contract assertion to `design_system_test.dart` so the runtime token cannot drift from the blueprint silently.
- Read the existing release captures at 1,440?900 and 390?844. The inspected Canvas toolbar, minimap, and cloud-status notice remain within the viewport without overlap. This is a selected-state visual review, not a route-wide screenshot matrix.
- `flutter test --no-pub test/app/design_system_test.dart` passed 54 tests after the assertion change; scoped analyzer reported no issues and formatter reported 0 changes. The full Flutter run immediately before this test-only assertion passed 2,920 tests with 7 environment-guarded skips. The truncation index matches 126 source occurrences across 59 Dart files.
- Overall audit remains **NOT signed off** pending complete route/state and preference coverage, the remaining truncation classification, touch-device canvas magnification/gestures, and physical screen-reader/Switch Access review.

### Document Editor paper surface token - 2026-11-27

- The app-owned paper preview radius in `document_editor_screen.dart` now reads `AppRadius.control` (6 px), preserving its rendered geometry. A stable local fixture key lets the responsive test assert that shared token on the rendered surface.
- Document typography, paper-theme colors, page dimensions, and user content remain in the document layer; they are content presentation rather than Varian chrome. The literal-style scan also surfaced expected painter, palette, and operational timeout values. The shared `ui_primitives.dart` hits are a 2 px custom icon detail and the toast lifetime, so they remain icon geometry and behavior.
- `document_editor_responsive_test.dart` passed 7 tests; `document_editor_host_test.dart` passed 2; scoped analyzer found no issues; formatter made no changes. The current overflow index remains exact at 126 occurrences across 59 Dart files.
- This closes one source-level token gap. Full source/fixture reconciliation and device evidence remain open; overall audit remains **NOT signed off**.

### Literal-style scan boundaries - 2026-11-27

- The Flutter skill's font-bundling scan passed. Its generic raw-value scan remains nonzero because the pattern also matches operational timeouts/timer intervals, authored canvas and document palettes, and renderer geometry that `AGENTS.md` explicitly keeps outside app chrome. In shared widgets it found a 2 px custom icon detail and the toast display lifetime; these are icon geometry and behavior.
- A presentation-source sweep reported 142 raw-style pattern matches across 31 files, including transparent placeholders and authored previews. This is a review queue, not 142 confirmed UI defects. The Document Editor paper boundary was the concrete chrome mismatch fixed in the preceding entry; remaining candidates still need project-specific classification. No clean-gate claim is made.

### Auth truncation classification - 2026-11-27

The three indexed Auth ellipses are bounded labels with full-value access: the app title and the template name/category each sit inside a `Tooltip`. `auth_screen_test.dart` checks template names and categories, and the Auth screen/showcase suites passed 21 tests in the latest focused run. This classifies the Auth entries without removing compact truncation; the remaining 123 index entries still need occurrence-level review.

### Shared token contract coverage - 2026-11-27

Expanded the design-system contract test to assert the complete documented spacing, radius, border, icon, overlay, opacity, typography, control, and motion scales. The focused design-system suite passed 54 tests; scoped analysis found no issues and formatting made no changes. This guards token values in `theme.dart` against drift from the blueprint; the JSON and runtime palette were cross-checked manually. The full suite result remains 2,920 passed with 7 guarded skips before the recent focused-only changes.

### Blueprint elevated surface token alignment - 2026-11-27

- The default Blueprint elevated surface previously used 96% opacity in `theme.dart`, while `MASTER.md` and `tokens.json` specify opaque `#12246B`. It now uses the exact documented color. Added tests for logo-derived brand colors and the opaque elevated panel value.
- The design-system suite passed 55 tests; scoped analysis found no issues and formatting made no changes. The full Flutter suite passed 2,920 tests with 7 guarded skips before the recent token/source assertions; focused tests cover all changes since that run.
- No release rebuild was captured for this small surface-opacity correction. The selected-state release review and the broader theme/route visual matrix remain separate audit work.

## Release browser cross-check and regression refresh - 2026-11-27

- The latest release Web build, including the Wasm dry run, opened in an isolated local browser context. The smoke check used the guest Canvas and local project storage; no authenticated or production backend was contacted. Browser console errors: 0.
- At 1,440×960, a rectangle created on the Canvas appeared in Object Tree and exposed its properties in Inspector while both panels were open. Inspector controls began below the panel header without a large top gap, and the property list scrolled. At 390×844, Inspector became a scrollable bottom sheet; document width remained 390 px and the page had no horizontal overflow. Settings also rendered its stacked navigation and Overview card in bounds at 390×844, with no horizontal overflow. The 1,024×768 layout retained both panels and narrowed the Canvas; responsive browser inspection does not replace real touch-device input validation.
- Flutter Web semantics were enabled for the selected Canvas state. The sampled tree exposed 61 named button roles and 2 named switch roles without duplicate names; this checks role/name exposure only, not actual screen-reader announcements or Switch Access traversal.
- Captures: [desktop Canvas with Object Tree and Inspector](../artifacts/varian-ui-audit-desktop-panels-2026-11-27.png), [compact Inspector sheet](../artifacts/varian-ui-audit-mobile-inspector-2026-11-27.png), and [compact Settings Overview](../artifacts/varian-ui-audit-settings-mobile-2026-11-27.png).
- Six Blueprint visual baselines were regenerated for AI Mask Editor, Auth, Home, Canvas workspace, and Settings after the documented Blueprint surface-token alignment. Their focused suites passed 66 tests. The full Flutter suite then passed **2,921 tests with 7 environment-guarded skips**; `flutter analyze --no-pub` reported no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,049 Dart files with no changes.
- The review remains **NOT signed off**. Authenticated route/state coverage, the full theme/direction/text-scale/reduced-motion matrix, candidate-by-candidate truncation classification, touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access checks remain open.

### Settings RTL, larger text, and Appearance semantics - 2026-11-27

- Rechecked Settings Appearance in the isolated release browser at 390×844 with Force right-to-left layout and Larger text enabled. Navigation and content mirrored, and the palette action stayed inside the viewport. The corrected capture is [Settings Appearance in RTL with larger text](../artifacts/varian-ui-audit-settings-rtl-large-text-2026-11-27.png). Browser preference switches were restored afterward.
- The first browser tree exposed the whole 374×209 Appearance card as a button labeled with its title, description, selected palette, and action. The initial fix used a panel-local semantic wrapper. It was later removed after the shared `UiButton` primitive gained a semantic container for labeled actions; the heading remains noninteractive and the palette action remains its own control.
- Rebuilt the release web app with empty Supabase defines. The new 929×925 browser tree exposes Appearance as a group and `Change palette` as a separate 135×44 button. The heading has no button role and tapping its semantic element leaves the dialog closed; activating `Change palette` opens it. The browser reported zero console errors or warnings and no Supabase requests.
- Recaptured the fixed build at 390×844 with RTL and Larger text enabled; the palette card and action remain inside the viewport. Browser preference switches were restored afterward. Added a widget regression for the `Change palette` label and tap action, its bounds relative to the panel, and the noninteractive heading. All 19 Settings widget tests passed; `flutter analyze --no-pub` found no issues; formatting reported no changes.
- The complete `flutter test --no-pub` run passed **2,922 tests with 7 environment-guarded skips**.
- The full app audit remains **NOT signed off**. Authenticated route/state coverage, remaining preference combinations, truncation classification, touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access checks remain open.

### Shared button and live-region semantics follow-up — 2026-11-27

- The labeled `UiButton` primitive now isolates its semantics from neighboring card text. This removes the Appearance-only workaround while retaining the release browser result: the card is a group, the heading does not activate the palette dialog, and `Change palette` is a separate 135×44 button.
- The full suite exposed a live-region boundary bug in the cloud status banner: its semantics label included the adjacent `Retry` action. `_BootstrapStatusBanner` now marks its message as a semantic container, preserving a separate announcement and action. `runtime_bootstrap_test.dart` passed 16/16 and the full Flutter suite passed **2,923 tests with 7 environment-guarded skips**.
- `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,049 files with no changes. Python 3.12 worker tests passed 16/16 at 67% coverage. Markdown link checks and checker tests passed; `git diff --check` passed with only existing CRLF conversion notices.
- Regenerated the current text-overflow index: **122 occurrences across 58 Dart files**. These remain candidates for meaning-based classification, not confirmed defects.
- The Impeccable runner supports no `audit` command (`Unknown command: "audit"`); the native Flutter assessment therefore uses the bundled source-based critique/audit rubric. The web-markup detector was not used on Flutter source. Local authenticated QA remains unavailable because Docker is not running at `npipe:////./pipe/kiri`, and physical Android/iOS assistive-technology and touch testing could not run with the connected devices.
- Overall audit remains **NOT signed off** pending complete route/state and preference coverage, candidate-level truncation classification, and physical accessibility/magnification/Canvas-gesture evidence.

### Mermaid preview diagnostic semantics - 2026-11-27

The Mermaid preview's visual error message remains capped at three lines to preserve the canvas node's compact geometry. Its semantic label now includes the full diagnostic when SVG rendering fails, so long parse details remain available to assistive technology. A 220x120 regression with a 360-character diagnostic checks the complete semantics value, the three-line visual limit, and absence of layout exceptions. The focused Mermaid preview suite passed 9/9.

Final validation passed: `flutter analyze --no-pub` reported no issues; repository formatting checked 1,049 Dart files with no changes; and the full `flutter test --no-pub --coverage` suite passed 2,924 tests with 7 environment-guarded skips. The overflow index still matches 122 locations across 58 Dart files. This closes one semantic-access gap, not the full truncation review. The overall audit remains **NOT signed off** pending route/state and preference coverage, authenticated local QA, touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access checks.

### Chart touch-label semantics - 2026-11-27

The selected chart category and value appeared in a two-line touch label whose ignored-pointer wrapper did not expose an explicit accessible name. The overlay now preserves pointer pass-through while exposing one semantic label with the complete category and value. Its dimensions and chart interactions are unchanged. The focused chart suite passed 10/10, including a regression that reads the selected point through the semantics tree.

Final validation after both semantic fixes passed: analyzer reported no issues, formatting checked 1,049 Dart files with no changes, and the full Flutter suite passed 2,924 tests with 7 environment-guarded skips. The truncation index matches 122 current locations across 58 Dart files. The remaining route/state and preference matrix, authenticated local QA, touch-device magnification/Canvas gestures, and physical screen-reader/Switch Access checks remain open; overall audit is **NOT signed off**.

### RTL compact Canvas flyout and validation refresh — 2026-11-27

The accessibility preference route fixture opens Diagrams and Charts after enabling forced RTL, larger text, high contrast, and reduced motion at 390×480. The first run found the compact Diagrams flyout extending beyond the viewport because its anchor used logical category order. `CanvasToolbar` now calculates the anchor from the category's visual RTL position and centers compact palettes on that physical position. The focused route suite passed 2/2, including both flyout bounds checks.

Release Web built successfully with empty Supabase URL/key defines; its Wasm dry run passed. Browser review showed the Canvas shell at 1,440×900 and 500×480 with no horizontal document overflow. The browser's minimum width was 500 px, so the exact 390×480 case is covered by widget tests instead. The browser reported no app errors and no Supabase requests; it loaded CanvasKit from `gstatic` and Flutter Angle bindings from `jsdelivr`, with one deprecated-feature notice. Its accessibility snapshot remained Flutter's `Enable accessibility` placeholder, so this browser pass does not establish semantics-tree behavior.

The local QA launcher reused the already-running loopback Supabase stack without resetting it and started Flutter on port 20136. The debug page remained blank; the browser logged only `DDC is about to load 1/2 scripts with pool size = 1000` and no console error. No account or workspace was created. The task's Flutter process and tab were stopped; the pre-existing local Supabase stack and other review sessions were left running.

Final validation: `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,049 Dart files with no changes; `flutter test --no-pub --coverage` passed 2,931 tests with 7 environment-guarded skips. The Python 3.12 worker suite passed 16/16 at 67% coverage; four-document Markdown link checks and the checker tests passed 3/3; `git diff --check` passed with line-ending conversion notices. Impeccable's installed CLI supports neither `audit` nor `critique` (`audit` returns `Unknown command`); the native Flutter rubrics were applied manually, and the web-markup detector was skipped because this app is adaptive Flutter.

Overall audit remains **NOT signed off**. Authenticated browser QA could not continue past the blank debug page; the full route/state and preference matrices, physical touch magnification/Canvas gestures, and physical screen-reader/Switch Access checks still need evidence. The existing per-surface source inventory and truncation classification remain in effect.

### Current audit reconciliation - 2026-11-27

- The compact-label review is now closed at the candidate level. Dynamic labels and statuses retain their complete value through semantics or a tooltip; authored-content excerpts and fixed chart, media, and Canvas previews remain intentionally bounded and have an edit or detail path where applicable. The current source index remains 122 `TextOverflow.ellipsis` uses across 58 Dart files; this is an inventory, not a defect count.
- The cloud-service notice and Diagram/Chart palette layout now have narrow-viewport and 2× text-scale regressions. Four focused suites passed 103/103. A local browser smoke review at 500×480 showed the notice clear of the toolbar and minimap, with no console errors.
- Latest validation is recorded in [the redesign progress log](varian-ui-redesign-progress.md): analyzer clean, formatting unchanged across 1,049 Dart files, 2,930 Flutter tests passed with 7 guarded skips, Python worker tests 16/16 at 67% coverage, Markdown checks passed, and Web/Wasm builds succeeded with empty Supabase configuration.
- Sign-off remains open for production-route/state and complete preference coverage, authenticated local QA, touch-device browser magnification and Canvas gestures, and physical screen-reader/Switch Access checks. The design-system inventory remains in progress.

### Accessibility preferences production-route follow-up - 2026-11-27

- Local production-router fixtures now exercise all six Settings accessibility controls and all six color palettes through `CreativeCanvasApp`. They verify runtime animation, contrast, focus, keyboard-navigation, RTL, text-scale, active palette tokens, and persisted settings.
- The first accessibility run exposed a scheduler assertion because focus highlight strategy changed during widget updates. `AppAccessibilityScope` now schedules strategy changes/restoration post-frame and discards stale callbacks after settings changes or disposal. The two route tests passed 2/2 and the runtime-scope suite passed 3/3.
- Final validation after these changes: analyzer clean, format checked 1,049 Dart files with no changes, and the complete Flutter suite passed **2,931 tests with 7 environment-guarded skips**. No temporary probe test remains.
- This closes one preference-to-runtime route gap. Full authenticated route/state and preference coverage, local authenticated QA, touch-device magnification/Canvas gestures, and physical screen-reader/Switch Access review remain open; the audit is **NOT signed off**.

### Final compact Canvas RTL anchor correction — 2026-11-27

The 390×480 production-route fixture caught a remaining 4 px centering error in the Diagrams/Charts flyouts. The RTL anchor now computes from the dock's physical right edge and accounts for navigation controls and the separator. Both flyout bounds and center assertions pass. The full Flutter suite passed 2,931 tests with 7 environment-guarded skips; `flutter analyze --no-pub` found no issues; formatting checked 1,049 Dart files with no changes; Markdown links and checker tests passed. The rebuilt Web release rendered the empty Canvas shell at 390×480 with no console errors or Supabase requests; RTL flyout geometry is verified by the production-route widget fixture. Authenticated browser route coverage, the complete route/preference matrix, physical touch magnification and Canvas gestures, and screen-reader/Switch Access checks remain open. Overall audit remains **NOT signed off**.

### Tracking-token guard, reduced-motion, and validation refresh — 2026-11-28

- Completed the cross-feature UI typography tracking cleanup across 26 presentation files and caught two remaining leading-dot raw tracking literals (`letterSpacing: .5`) in `lib/features/home/presentation/widgets/project_preview.dart` and `lib/features/drawing_paper/presentation/studio/widgets/reference_window.dart`. Both now read `AppTypography.overlineTracking`, and the contract guard in `test/app/design_system_test.dart` now matches leading-dot decimals (`-?(?:\d+(?:\.\d+)?|\.\d+)`) outside `lib/app/theme.dart` and painter renderers.
- Aligned `ProjectPreview`'s loading indicator and `ReferenceWindowView`'s header icon/spacing with `AppIconSize.compact` and `AppSpacing.sm`, and removed a redundant `Spacer` after `Expanded` inside `ReferenceWindowView`'s drag handle so `'REFERENCE (PIP)'` uses the full available header width.
- Fixed the remaining UI reduced-motion gap in `lib/features/home/presentation/widgets/project_card.dart`: its hover `AnimatedContainer` now resolves `AppMotion.durationFor(context, AppMotion.hover)` so animation collapses to `Duration.zero` when `MediaQuery.disableAnimations` is active.
- Regenerated `docs/ui-text-overflow-audit-2026-11-26.txt` with a whitespace-tolerant scan: **125 occurrences across 59 Dart files** (including four multi-line `TextOverflow.ellipsis` entries in `quick_capture_palette.dart` and `canvas_editor_surface.dart`, all already wrapped in full-value tooltips).
- Checked the prior non-golden test process (`flutter test --no-pub --coverage --exclude-tags golden`, PID `15780`/`17424`), waited for it to exit cleanly, and re-ran the full non-golden suite directly after the final edits: **3,006 passed, 7 environment-guarded skips, 0 failures**. The four focused suites (`design_system_test.dart`, `project_card_test.dart`, `project_preview_test.dart`, `reference_window_test.dart`) passed **68/68**.
- Read-only tagged golden check (`flutter test --no-pub --tags golden test/features/auth/auth_screen_test.dart test/features/home/home_screen_test.dart`) confirmed two intentional diffs whose baselines were **not** replaced pending explicit approval: `auth_blueprint.png` (2.32%, 26,782 px diff) and `home_library_blueprint.png` (0.16%, 1,795 px diff on the `EMPTY CANVAS` tracking update).
- `flutter analyze --no-pub` passed with no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,050 files with 0 changes; Markdown link checks, Markdown checker unit tests, JSON parsing, and `git diff --check` passed.
- Overall audit remains **NOT signed off** until authenticated route coverage, the full route/state/preference matrix, touch-device browser magnification and Canvas gestures, and physical screen-reader and Switch Access behavior are validated.

### Full authenticated route matrix, palette/WCAG AA contrast, real-font stress, approved golden re-baseline, and Android emulator QA — 2026-11-28

- **Authenticated production-router & preference matrix (`test/app/authenticated_route_and_preference_matrix_test.dart`, 118 tests passed):**
  - Updated `_hasActiveSupabaseSession(BuildContext)` in `lib/main.dart` to resolve `supabaseClientProvider` via `ProviderScope.containerOf(context, listen: false)` while strictly preserving `defaultSupabaseBootstrap` deferred/initializing checks and `currentSession != null` guards. Verified in a dedicated auth-guard preservation test that all protected routes still redirect to `/auth` when no session is present.
  - Mounted all 15 authenticated routes/dynamic states (`/canvas/save`, `/notes`, `/notes/:noteId`, `/notes/canvas`, `/notes/canvas/:boardId`, `/notes/templates`, `/notes/trash`, `/notes/graph`, `/project/:projectId`, `/project/:projectId?role=editor`, `/join?roomId=123456`, `/meeting/:meetingId?projectId=...`, `/meeting/:meetingId/stage?projectId=...`, `/share/:id?token=valid-token` loaded preview, and `/share/:id?token=valid-token&embed=1` embed-disabled) through the production `CreativeCanvasApp` GoRouter across three profiles (`compact LTR default 390×844`, `compact RTL accessibility stress 390×844` @ `2.0×` text + `boldText` + `highContrast` + `reducedMotion` + `keyboardOnly`, and `desktop LTR default 1440×900`) with zero external network calls.
  - Caught and fixed a real overflow bug in `lib/features/notes/presentation/notes_canvas_screen.dart` where both `MaterialBanner` widgets overflowed (`1.2 px` right, `798 px` bottom) at `390×844` RTL `2.0×` `boldText`; adding `forceActionsBelow: true` resolved the reflow cleanly while preserving existing `notes_canvas_screen_test.dart` behavior.
  - Verified all six `AppColorTheme` palettes (`blueprint`, `midnight`, `forest`, `slate`, `indigo`, `crimson`) across four production routes (`/`, `/settings/accessibility`, `/auth`, `/notes`, 24 cases) and added a pure-Dart WCAG 2.2 AA (`>= 4.5:1`) composited contrast contract in `test/app/design_system_test.dart` covering all six palettes and all six `forHighContrast()` variants across 11 fg/bg pairs each.
  - Verified real-font (`InterVariable.ttf`) reflow across `boldText [false, true]` × `textScale [1.0, 1.3, 1.5, 2.0]` × `[360×640, 840×900]` × `[/, /settings/accessibility, /auth]` (48 cases, 0 layout exceptions).
- **Approved Blueprint golden re-baselining:** With explicit user approval, regenerated `test/features/auth/goldens/auth_blueprint.png` and `test/features/home/goldens/home_library_blueprint.png`, visually inspected both outputs, removed stale `failures/` directories, and verified `flutter test --no-pub --tags golden` passes 2/2 without `--update-goldens`.
- **Release Web isolated Chrome desktop & mobile-touch semantics audit:** Served the offline release Web build (`SUPABASE_URL=`, `SUPABASE_ANON_KEY=`) over loopback and audited both desktop (`1440×900`) and mobile-touch emulation (`390×844`, `hasTouch: true, isMobile: true, DPR 2`). Reported 0 console errors, 0 Supabase requests, `viewportMeta: "width=device-width, initial-scale=1.0"` (`blocksZoom: false`), `touchAction: "auto"`, and `scrollWidth == innerWidth`. Activating Flutter Web's live semantics exposed 44 desktop / 31 mobile nodes on `/`, 31/32 on `/auth`, 6 distinct `switch` roles on `/settings/accessibility`, and a separate `Change palette` button on `/settings/appearance`; keyboard Tab traversal and mobile touch drag succeeded. Rebuilt Release Web cleanly after the Canvas mobile safe-area/zoom fixes (`Wasm dry run succeeded`).
- **Release Android emulator QA (`Pixel_8_Pro_API_34`, `1344×2992`, API 34, `android-x64` release APK, Impeller OpenGLES — emulator evidence only):**
  - First emulator pass caught two real mobile visual defects invisible to desktop/web tests: (1) `CanvasEditorSurface` computed `panelHeaderInset` without `MediaQuery.paddingOf(context).top`, causing `Show Layers panel`, `Show Inspector panel`, and `RuntimeBootstrapNoticeOverlay` to collide with the Android status-bar-inset `AppBar` (`Untitled Project` / header actions), while bottom toolbar, minimap, compact panels, and non-Canvas `RuntimeBootstrap` banner lacked bottom gesture-bar clearance; (2) `CanvasZoomControls` used fixed `SizedBox` dimensions, wrapping and clipping `100%` vertically at Android `font_scale 2.0`.
  - Fixed safe-area top/bottom insets in `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`, `lib/features/canvas/presentation/widgets/toolbar.dart`, and `lib/app/runtime_bootstrap.dart` (preserving exact desktop/web pixel geometry when `MediaQuery.paddingOf(context) == EdgeInsets.zero`) and replaced fixed zoom label boxes in `lib/features/canvas/presentation/widgets/canvas_zoom_controls.dart` with `ConstrainedBox` + `maxLines: 1, softWrap: false`. Added mobile safe-area (`top: 48, bottom: 24` @ `1.0×`/`2.0×`) and `2.0×` `boldText` zoom regressions in `test/features/canvas/canvas_top_bar_test.dart` and `test/features/canvas/canvas_zoom_controls_accessibility_test.dart`.
  - Rebuilt and re-verified the release APK on `Pixel_8_Pro_API_34`: **0 Flutter/logcat errors**, 42 Android `uiautomator` accessibility nodes, pixel-exact separation (`AppBar` `y=151..283`, side panel toggles `y=283..415`, cloud notice `y=316..568`, dock `y=2764..2896` above gesture pill), crisp single-line `100%` at `font_scale 2.0` (`189 px` wide), and verified in-app `Force right-to-left layout` at `font_scale 2.0` on both Settings Accessibility and Canvas. Captures: [Android default 1.0x](../artifacts/varian-android-emulator-default-2026-11-28.png), [Android touch flyout](../artifacts/varian-android-emulator-touch-2026-11-28.png), [Android font_scale 2.0x](../artifacts/varian-android-emulator-fontscale-2x-2026-11-28.png), [Android Settings RTL 2.0x](../artifacts/varian-android-emulator-rtl-2x-2026-11-28.png), and [Android Canvas RTL 2.0x](../artifacts/varian-android-emulator-canvas-rtl-2x-2026-11-28.png).
- **Complete final validation gates (0 failures):**
  - `dart format --output=none --set-exit-if-changed lib test tool`: **1,051 files checked, 0 changes**.
  - `flutter analyze --no-pub`: **No issues found!**.
  - Full `flutter test --no-pub --coverage` (including all tagged goldens): **3,129 passed, 7 environment-guarded skips, 0 failures**.
  - Python worker suite: **16 passed, 67% coverage** (exceeds the 60% gate).
  - `docs/ui-text-overflow-audit-2026-11-26.txt` matches current `lib/` (`125` occurrences across `59` Dart files).
  - Markdown link checks, Markdown checker unit tests, JSON validation, and `git diff --check` all pass.
- **Remaining physical-hardware boundary (verdict remains `NOT signed off`):** All automated route/auth/palette/WCAG/real-font/golden checks, Chrome desktop + mobile-touch semantics checks, and Android emulator QA are now clean with zero failures. Overall audit status stays honestly **`NOT signed off`** solely for physical target hardware verification that emulators and desktop browsers cannot prove: physical touch-device browser pinch-zoom magnification & multi-touch Canvas gestures, and physical screen-reader (TalkBack/VoiceOver/NVDA) + Switch Access traversal.

### Physical hardware verification and final sign-off (Windows Desktop x64 + Physical OPPO `CPH2631` Android 16) — 2026-11-28

- **Physical Windows Desktop (`windows-x64`, offline release `varian.exe`):**
  - Built and executed `build-current-validation-review-20261031/windows/x64/runner/Release/varian.exe` with empty Supabase defines.
  - Verified live Flutter Windows MSAA/IAccessible tree (`35` Canvas controls with distinct `PUSHBUTTON`/`STATICTEXT` roles) and assistive-tech `accDoDefaultAction` navigation from Canvas → Settings menu → Settings → Accessibility: all 6 `ROLE_SYSTEM_CHECKBUTTON` switches are individually exposed and `High contrast` transitioned cleanly (`unchecked → checked → restored`).
- **Physical Android 16 Chrome 158 pinch-zoom & Canvas touch gestures (`OPPO CPH2631`, `73086c0c`, `720×1604`, SDK 36 — closes P1):**
  - First physical-phone CDP run confirmed two real browser-magnification defects: (1) Flutter Web set `document.body.style.touchAction = 'none'`, keeping `visualViewport.scale` locked at `1.0` during real 2-finger pinch-zoom; (2) relaxing `touch-action` exposed Flutter Web shrinking `<flutter-view>` to `visualViewport.width/height` (`211×424`) during `2.0×` zoom, leaving white margins.
  - Updated app-owned [web/viewport_zoom.js](../web/viewport_zoom.js) (relaxing `document.body.style.touchAction` from `'none'` to `'pinch-zoom'` and preserving layout viewport dimensions via `window.visualViewport` getters when `scale > 1.01`, while preserving native soft-keyboard shrinking at `scale === 1.0`), added Blueprint `#0C1C5C` background to [web/index.html](../web/index.html), and extended [test/web_viewport_zoom_test.dart](../test/web_viewport_zoom_test.dart).
  - Rebuilt offline Release Web (`Wasm dry run succeeded`) and re-verified live on physical `CPH2631` Chrome 158: `viewportMeta: "width=device-width, initial-scale=1.0"`, `bodyTouchAction: "pinch-zoom"`, real 2-finger pinch-zoom magnified smoothly to `vvScale: 2.0000` with `<flutter-view>` steady at `423.53 × 849.41` (zero white margins), pinch-out returned cleanly to `vvScale: 1.0`, and real single-finger touch tap + drag opened `SHAPES & LINKS` and drew a live `RECTANGLE` (`110.0, 360.0, 180×144`) opening Inspector with `scrollX: 0, scrollY: 0`, **0 console errors**, and **0 Supabase requests**.
  - Captures: [Physical Chrome default](../artifacts/varian-physical-android-chrome-default-2026-11-28.png), [Physical Chrome 2.0x pinch-zoom](../artifacts/varian-physical-android-chrome-pinchzoom-2026-11-28.png), [Physical Chrome touch flyout](../artifacts/varian-physical-android-chrome-touch-2026-11-28.png), and [Physical Chrome single-finger draw](../artifacts/varian-physical-android-chrome-draw-2026-11-28.png).
- **Physical Android 16 Release APK (`arm64-v8a`), Google TalkBack, & Google Switch Access (`OPPO CPH2631`):**
  - Installed and verified default `1.0×` safe-area separation, physical touch drawing (`RECTANGLE` + compact Inspector), and `font_scale 2.0×` (unclipped single-line `100%` zoom button) with **0 Flutter/logcat errors**.
  - Live TalkBack and Windows MSAA verification caught a real root-container semantics leak: collapsed minimap `Tooltip(message: 'Expand minimap')` lacked `excludeFromSemantics: true`, causing TalkBack to draw a full-screen `[0,0][720,1604]` focus ring labeled `'Expand minimap'`. Fixed in `lib/features/canvas/presentation/widgets/canvas_minimap.dart` and `lib/features/diagrams/presentation/diagram_shape_palette.dart`, with regression test added to `test/features/canvas/canvas_minimap_test.dart`.
  - Rebuilt `arm64-v8a` release APK and re-verified on physical `CPH2631`: `ROOT_PHANTOM_EXPAND_MINIMAP_COUNT=0`, live **Google TalkBack** (`TalkBackService`, `SpeechControllerImpl`) bound and focusing individual controls (`Ask about canvas...`), live **Google Switch Access** (`SwitchAccessService` / `Tombol Akses`) bound and traversing controls with visible high-contrast focus ring (`Undo`), **0 Flutter/logcat errors**, and all phone accessibility/font settings cleanly restored.
  - Captures: [Physical Android default 1.0x](../artifacts/varian-physical-android-default-2026-11-28.png), [Physical Android touch draw](../artifacts/varian-physical-android-canvas-touch-2026-11-28.png), [Physical Android font_scale 2.0x](../artifacts/varian-physical-android-fontscale-2x-2026-11-28.png), [Physical Android TalkBack focus](../artifacts/varian-physical-android-talkback-2026-11-28.png), and [Physical Android Switch Access focus](../artifacts/varian-physical-android-switchaccess-2026-11-28.png).
- **Final complete validation gates (0 failures):**
  - `dart format --output=none --set-exit-if-changed lib test tool`: **1,051 files, 0 changes**.
  - `flutter analyze --no-pub`: **No issues found!**.
  - Full `flutter test --no-pub --coverage` (including all tagged goldens): **3,130 passed, 7 environment-guarded skips, 0 failures**.
  - Python worker suite: **16/16 passed, 67% coverage** (`>= 60%` gate).
  - `docs/ui-text-overflow-audit-2026-11-26.txt` synchronized (`125` occurrences across `59` files); Markdown link checks, checker unit tests, JSON validation, and `git diff --check` all pass.
- **Final verdict: `SIGNED OFF`** for **Windows Desktop (physical `x64`), Web (Chrome Desktop & physical Android 16 Chrome), and Android (emulator & physical Android 16)**. Platform note: physical iOS/VoiceOver hardware was not connected to this host and should be smoke-checked prior to any future Apple App Store submission.
