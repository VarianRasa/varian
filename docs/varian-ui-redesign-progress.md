# Varian UI redesign progress

## Design authority

`design-system/varian/MASTER.md` defines the compact desktop-first direction. `design-system/varian/tokens.json` records its machine-readable values. Flutter implementations consume `AppTokens` and semantic layout, typography, spacing, radius, border, control, icon, overlay, progress, elevation, opacity, and motion tokens from `lib/app/theme.dart`, with shared controls and surfaces in `lib/app/widgets/ui_primitives.dart`. Feature work should extend these sources instead of introducing a parallel visual system.

The product reference remains a collaborative canvas editor for creative users. Preserve the canvas as the primary workspace, compact studio chrome, readable hierarchy, consistent focus/selection/locked states, and motion that honors reduced-motion settings.

## Work covered

Implementation and review work spans the application shell and responsive contracts; authentication and onboarding; project/workspace home; canvas, layers, inspector, toolbars and floating panels; AI tools; reusable assets and capture inbox; diagrams and charts; collaboration and comments; drawing studio; documents and notes; import/export and recovery; presentation; and media, PDF, and 3D surfaces. Existing routing, canvas operations, persistence, collaboration contracts, and feature state are retained and covered by regression tests.

Shared theme and UI primitives centralize colors, type, spacing, radii, control sizes, surfaces, buttons, fields, menus, dialogs, badges, and interaction feedback. Feature-level responsive and accessibility work uses scrollable content regions, explicit semantics, keyboard focus, reduced-motion handling, and scaled text where layouts need to grow.

## Latest audit changes

- Project cards reserve additional grid height as text scale increases. Long project names wrap to two lines and expose their full value through a tooltip and the existing card semantics.
- Asset catalog cards increase their grid row height with text scale. Truncated names and licensing/creator metadata expose their full values through tooltips. Asset list rows wrap long titles and metadata rather than clipping them to fixed line counts.
- Capture titles use up to two lines and expose the full title through a tooltip. Capture body text remains a short preview inside its independently scrolling list; the full text remains in the `Text` semantics value.
- AI attachment/source names expose their full values through tooltips. Component names and details wrap and expose full metadata. Notes folder and revision titles expose their full values while retaining compact list rows.
- Added widget regressions for project and catalog layouts at 200% text scale.
- The global cloud-status notice now uses a 520 px maximum-width token shared by `MASTER.md`, `tokens.json`, and `AppOverlaySize`. Its position follows the active route: compact canvas layouts keep it below the header controls, wide canvas layouts keep it above the toolbar, and non-canvas pages place it at the bottom. This prevents overlap with the canvas toolbar, minimap, and Settings content while retaining retry, dismiss, and live-region semantics.
- PDF sidebar tab labels now wrap instead of clipping when the viewport or text scale is constrained. A 320 px, 200% text-scale regression covers the sidebar header.
- Asset upload failure summaries remain compact, while a tooltip exposes the full error details when the visible summary is truncated.

Truncation is not a blanket defect: canvas object labels, command/menu previews, and compact metadata may need bounded layouts. The current whitespace-tolerant source scan finds `TextOverflow.ellipsis` in 59 Dart files (125 occurrences). Candidate-level review is complete; the index remains a maintenance queue, not a defect count. Keep bounded previews intentional, expose complete labels, and reflow text that carries essential status or instructions.

## Validation

| Check | Result |
|---|---|
| Dart formatting: `dart format --output=none --set-exit-if-changed lib test tool` | Passed; 1,049 files, no changes |
| `flutter analyze` | Full analyzer passed with no issues |
| Focused project-card, asset-catalog and capture suites | Passed; 22 tests |
| Focused AI/component suites | Passed; 30 tests |
| Focused Notes suites | Passed; 15 tests |
| Focused PDF sidebar suite | Passed; 9 tests, including 320 px and 200% text scale |
| Asset catalog dialog regression | Passed; 4 tests, including full upload-error details in a tooltip |
| Route-aware bootstrap notice suite | Passed; 15 tests covering narrow, medium, desktop, Settings placement, RTL, retry, and dismiss behavior |
| `flutter test --no-pub --coverage` | Latest full run passed 2,934 tests, 7 environment-guarded skips |
| Mermaid and chart semantics regressions | Passed; 19 focused tests |
| Release web build | Passed with empty Supabase URL/key defines; Canvas panel handoff checked at 390×844 and 1,440×900 |
| Browser check | Zero errors/warnings and no Supabase requests; Canvas panel handoff verified in one tap, and the cloud notice stays clear of the panel controls |
| Worker suite | Passed on 2026-11-27; 16 tests, 67% coverage against the 60% gate |

## QA limits and remaining work

The latest local authenticated QA attempt reused the existing loopback Supabase stack without resetting it, but the Flutter debug page remained blank while DDC loaded scripts; no account or workspace was created. Release-browser evidence covers Canvas shell/panels, a selected object with Layers and Inspector, and Settings Overview at representative desktop and compact sizes; it does not walk every authenticated route/state. Widget tests cover representative semantics, keyboard activation, reduced motion, and scaled text. Flutter 3.44.8 replaces the app's scalable viewport tag with `maximum-scale=1.0, user-scalable=no`; an app-owned script removes the engine-injected zoom restrictions. Actual browser magnification and Canvas gesture behavior remain unverified on touch hardware, and physical screen-reader/Switch Access review remains open. The current route and evidence map is `docs/ui-audit-coverage-2026-11-27.json`; the October snapshot is historical.

The whitespace-tolerant source scan finds `TextOverflow.ellipsis` in 59 Dart files (125 occurrences). The PDF tab-label cases now reflow; the asset-upload error summary exposes its full details. Candidate-level review is complete, so retain ellipsis only where a bounded preview has a full-value semantic, tooltip, edit, or detail path. Raw color matches also include persisted canvas content, shape palettes, and content formatting, so classify app-owned chrome separately before replacing values. Continue reconciling the full route/state matrix and repeated feature components against the token source; this progress note is not a closure claim.

## Command palette semantics and capture preview classification — 2026-11-27

- Canvas command rows keep compact visual truncation, preserve full-value tooltips, and expose the full description as the semantic hint. A regression verifies the full title, description, and semantics hint.
- Capture body previews are intentionally limited to two lines; the accessible overflow menu opens the complete saved text in a scrollable, selectable dialog. Existing coverage checks this at 320×568 with 40 paragraphs.
- The command palette and keyboard-selection suites passed 4/4; the capture inbox suite passed 10/10. The source index remains a 127-occurrence review queue across 59 Dart files; other cases remain open for classification.
- Overall audit remains **NOT signed off** pending the complete route/state and preference matrix, remaining truncation classification, touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access review.

## Command and comment accessibility refinements — 2026-11-27

- Main Canvas and Quick Capture command lists now use concise semantic labels, full-description/shortcut hints, explicit disabled state, and list-order sort keys. Quick Capture suppresses duplicate child announcements while keeping visual tooltips and pointer selection.
- New Comment composer heading and keyboard instruction now wrap instead of clipping. A 240×480, 2× text-scale regression reports no layout exception.
- Focused Canvas palette and collaboration suites passed 20/20. After these changes, analyzer reported no issues, formatting checked 1,049 Dart files with no changes, and the full Flutter suite passed 2,919 tests with 7 environment-guarded skips. Markdown links and checker tests passed.
- The overflow index was regenerated with a whitespace-tolerant Dart source scan and remains 127 occurrences across 59 files. Remaining source classifications, route/preference coverage, touch-device magnification/Canvas gestures, and physical assistive-technology checks remain open.

## Source audit continuation — 2026-11-26

- Added the detailed design critique and source findings to [varian-ui-audit-2026-11-26.md](varian-ui-audit-2026-11-26.md). It scores the ten usability heuristics at 30/40, records the source-to-fixture gaps, and distinguishes content/rendering literals from app chrome.
- Reconciled 20 additional direct UI sources in [creative-studio-ui-inventory.md](creative-studio-ui-inventory.md). Notes context/organization panels and folder-dialog host geometry, standalone auth-template geometry, and several route compositions still need direct fixture checks.
- The current truncation inventory is 133 occurrences across 60 files; grouped counts appear in the audit report and all source locations are indexed in `docs/ui-text-overflow-audit-2026-11-26.txt`. Occurrences remain a review queue, not a defect count.
- The design-system raw-value scan reported 756 broad matches in 97 feature files. Most are authored object/document colors, renderer values, importer/exporter values, or timing constants. A narrower UI-style scan found 152 matches in 18 files, classified as content palettes/presets/renderers. No confirmed app-chrome color leak was found in that narrower set.
- The adaptive-layout scan flagged platform/capability branches only; the direct scan found no `MediaQuery.of(context).size`/inset layout reads and no orientation lock. The font-bundling check passed. Impeccable's native Flutter critique uses source-based Assessment A; its web-markup detector does not assess Flutter widgets and is excluded from the findings.
- Replaced broad `MediaQuery.of(context)` reads in `AppMotion` with `MediaQuery.disableAnimationsOf(context)`. The current full analyzer, formatter, and `flutter test --no-pub --coverage` validations pass; the latest full run completed with 2,868 tests passed and 7 environment-guarded skips.
- Shared primitive review found a hard-coded 16 px compact dialog heading. Added `AppTypography.compactSectionHeadingSize`, mirrored it in `tokens.json` and `MASTER.md`, and added contract assertions alongside the regular 17 px heading token. Full validation passed.
- Latest release web build used empty Supabase URL/key defines. Browser visual checks covered Canvas at 1,440×900 and 390×844; the compact Inspector-to-Layers handoff worked in one tap. The browser reported zero errors/warnings and no Supabase requests. This is representative panel evidence, not a complete route, authenticated-state, or physical-device review.

## Validation refresh — 2026-11-27

- Re-ran `dart format --output=none --set-exit-if-changed lib test tool`: 1,043 files, no changes; `flutter analyze`: no issues.
- Re-ran `flutter test --no-pub --coverage`: 2,868 passed, 7 skipped by environment guards.
- Re-ran the worker suite: 16 tests passed; coverage remains 67% against the 60% gate. Markdown link checks passed (1 document and 3 tests).
- Reviewed the latest 1,440×900 Canvas screenshot. The cloud notice sits below the toolbar and does not cover the AI panel controls. Browser checks at 929×925 and 390×844 reported zero errors/warnings and no Supabase requests.

## Follow-up - 2026-11-27

- Added a compact Canvas host regression for Mermaid source editing. At 390x844 the fixture opens the dialog from a double-tap on a local Mermaid object, checks dialog containment, saves edited source, and verifies the revision increments without leaving Canvas.
- Workspace Canvas and Note names now expose their full values through tooltips while retaining compact rows. Board History version names and checkpoint metadata also expose their full values without widening the dialog row.
- `canvas_top_bar_test.dart`, `workspace_panel_test.dart`, and `mermaid_editor_host_test.dart` passed together: 74 tests. The Workspace suite emitted its existing Drift multiple-database debug warning; the tests passed.
- Final validation passed: `dart format --output=none --set-exit-if-changed lib test tool` reported 1,044 files with no changes; `flutter analyze --no-pub` found no issues; `flutter test --no-pub --coverage` passed 2,871 tests with 7 environment-guarded skips; the worker suite passed 16 tests at 67% coverage; Markdown link checks and `git diff --check` passed. Git emitted pre-existing LF-to-CRLF notices.
- The 133-entry ellipsis queue and source-to-fixture reconciliation remain open; no audit sign-off is claimed.

## Follow-up - 2026-11-27: compact labels

- Full values now remain discoverable from compact collaborator and participant names, comment authors/repliers and timestamps, assignees, attachment names, recovery descriptions, presentation slide titles, and prototype interaction labels. Link-card title, description, and full URL use hover tooltips while keeping the canvas preview compact and its existing URL edit/open actions intact.
- Added a narrow-width regression for long comment metadata and extended existing collaboration, meeting, recovery, presentation, prototype, and link-card checks to verify the full-value tooltips.
- The source index was regenerated from `lib/`: 133 truncation occurrences across 60 Dart files. Each occurrence still needs classification; bounded authored-content and renderer previews remain intentional.
- Seven focused suites passed: 47 tests. The full `flutter test --no-pub --coverage` run then passed 2,872 tests with 7 environment-guarded skips. Final `flutter analyze --no-pub` found no issues, and `dart format --output=none --set-exit-if-changed lib test tool` checked 1,044 files with no changes.
- Worker validation passed 16 tests at 67% coverage (60% gate). Markdown link checks passed for `AGENTS.md` and 3 checker tests. `git diff --check` passed; Git printed its existing LF-to-CRLF notices.
- Browser/device review was not repeated for this tooltip-only batch. Earlier browser evidence still covers representative Canvas sizes, not every authenticated route or physical-device accessibility state.

## Follow-up - 2026-11-27: Notes Canvas card labels

- Notes Canvas note-card titles and IDs now expose their complete values through tooltips while keeping the card dimensions and four-line/single-line visual bounds unchanged. Markdown card previews remain intentionally clipped because they are content excerpts and the complete note is available from the existing Open note action.
- Added a widget regression for long note titles and IDs; the Notes Canvas screen suite passed 3/3.
- Regenerated the source index from `TextOverflow.ellipsis` matches only: 130 occurrences across 60 Dart files. This is still a candidate queue, not a defect count; the remaining occurrences need meaning-based review.
- `flutter analyze --no-pub` passed with no issues. `dart format --output=none --set-exit-if-changed lib test tool` checked 1,044 Dart files with no changes. `flutter test --no-pub --coverage` passed 2,880 tests with 7 environment-guarded skips.
- Built the web release with empty Supabase defines and rendered it in isolated Chrome at 1,440×900 and 390×844. Both views loaded with no console errors or warnings and made no backend requests. The 390 px view keeps the dock and panel controls within the viewport; the live page's semantics snapshot still exposes only Flutter's accessibility placeholder.
- The browser captures show the Canvas shell only; they do not cover authenticated routes, every panel/tool state, the theme/direction/text-scale/motion matrix, or physical-device assistive technology. Overall audit status remains **NOT signed off**.

## Follow-up - 2026-11-27: map and Drawing Studio labels

- Map location titles and search results, plus Drawing Studio preset details, now expose complete values through tooltips while preserving their compact one-line/two-line layouts and existing selection behavior.
- The focused map and Drawing Studio suites passed 27 tests. `flutter analyze --no-pub` found no issues; formatting checked 1,044 Dart files with no changes; the full Flutter suite passed 2,881 tests with 7 environment-guarded skips.
- Release web build passed with empty Supabase defines. Isolated Chrome rendered at 1,440×900 and emulated 390×844 with no console errors/warnings and no backend requests. The route/state, full accessibility preference matrix, and target-device screen-reader/switch-access checks remain open.

## Follow-up - 2026-11-27: compact Canvas and model-preview labels

- Frame preset names, variant names, vector-path action names and descriptions, 3D model names, and retry text now expose complete values through tooltips without widening their compact layout. Existing select, insert, retry, and canvas behavior remains unchanged.
- Focused frame preset, variant browser, vector-path tools, and Model3D suites passed 26 tests. Full validation passed: formatter checked 1,044 Dart files with no changes; `flutter analyze --no-pub` found no issues; the complete Flutter suite passed 2,881 tests with 7 environment-guarded skips; worker tests passed 16/16 at 67% coverage; Markdown link checks, 3 checker tests, and `git diff --check` passed. The release web build passed in 87.0 seconds with empty Supabase defines and a successful Wasm dry run. Isolated Chrome rendered the local Canvas shell at 1,440x900 and emulated 390x844; there were no console errors or Supabase requests. Chrome reported the `Intl.v8BreakIterator` deprecation and Wasm storage fallback, and its accessibility snapshot still contains Flutter's placeholder instead of the app semantics tree.
- Current source index count is 130 `TextOverflow.ellipsis` occurrences across 60 Dart files. Category counts in the audit report now match the current source scan. This remains a candidate queue, not a count of confirmed defects.
- Authenticated route and panel-state coverage, the full theme/direction/text-scale/reduced-motion matrix, browser magnification, and physical-device screen-reader/switch-access checks remain open. Overall status remains **NOT signed off**.

## Follow-up - 2026-11-27: Auth route review

- Added semantic-label regression coverage for the Email and Password fields plus full-value template-card name/category tooltips in test/features/auth/auth_screen_test.dart; the focused Auth suite passed 19/19, and formatting and focused analysis passed.
- Reviewed the isolated release /auth route at 390 x 844 and 1,440 x 900. Both sizes stayed in bounds and the template carousel remained available. No Supabase request or browser console error appeared.
- Emulated light color scheme but the app remained dark, consistent with a saved app theme preference. Light-theme review and full preference-matrix coverage remain open.
- Chrome accessibility snapshot still exposed Flutter web placeholder rather than the app semantics tree. Physical screen-reader/switch-access verification remains open.
- Stopped the isolated loopback server after review. Overall audit remains NOT signed off.

## Follow-up - 2026-11-27: Template picker description access

- Template picker cards now include their full description in the card semantics label and expose the full value through a tooltip. The visible description remains capped at three lines; card geometry and selection behavior stay unchanged.
- Auth tests passed 19/19, the focused template-picker suite passed 5/5, and the final full Flutter suite after both changes passed 2,884 tests with 7 environment-guarded skips.
- Full analyzer and formatting checks passed after both changes; the formatter checked 1,044 Dart files with no changes.
- Release web build after both tooltip/semantics changes passed in 80.8 seconds with empty Supabase URL/key defines. Isolated Chrome screenshots at 1,440 x 900 and 390 x 844 stayed in bounds; the empty Canvas root also rendered at 929 x 720. Console had zero errors/warnings and network inspection found no Supabase requests. Flutter accessibility placeholder remained outside the viewport, so the live app semantics tree could not be inspected. The route/theme/direction/text-scale/reduced-motion and device accessibility matrices remain partial. Overall status remains NOT signed off.

## Follow-up - 2026-11-27: Notes and PDF spacing tokens

- Replaced app-owned spacing literals in Notes Workspace, Templates, History, Notes Canvas, and the PDF viewer with the existing `AppSpacing` scale. Notes Canvas card insets now use `AppSpacing.md` (8 px) for both note and text cards, replacing the remaining 10 px inset while preserving card geometry, stored content, and actions.
- Added a local widget assertion for both Notes Canvas card insets. The complete Notes suite passed 304 tests before this final inset adjustment; after it, `notes_canvas_screen_test.dart` passed 3/3. `pdf_viewer_screen_test.dart` passed 10/10.
- Scoped analysis passed for seven source/test files with no issues. Formatting checked those seven files with no changes.
- No browser screenshots were collected for this spacing-only batch. Authenticated route/state review, full theme/direction/text-scale/reduced-motion coverage, browser magnification, and physical-device screen-reader/switch-access checks remain open. Overall audit status remains NOT signed off.

## Follow-up - 2026-11-27: Chart axis label access

- Long line/bar chart categories on the bottom axis now expose the complete authored value through a tooltip while retaining the compact one-line label and chart interactions.
- The `chart_node_widget_test.dart` suite passed 10/10 after the regression assertion was added. Scoped analysis found no issues in the source/test pair; formatting reported no changes.
- Chart palette labels already expose complete values through tooltips and semantics. This classifies the chart palette truncation candidates as bounded visuals with full-value paths; the global index remains 130 locations and still needs occurrence-level review.
- Final combined verification analyzed all nine touched Dart files without issues; formatting reported no changes. The local link check passed for all three audit documents, and the targeted whitespace scan found no trailing spaces.
- No browser screenshots were collected for this chart batch. Overall audit remains NOT signed off.

## Follow-up - 2026-11-27: Document and checklist spacing

- Document Editor Save actions now use the 8 px spacing token and its save-status gap uses 6 px. Checklist task rows and metadata badges now use the shared 2–8 px spacing scale instead of 10 px/5 px/1.5 px literals.
- Added fixture assertions for the desktop Save action padding and the checklist task row/badge insets. `document_editor_responsive_test.dart` passed 6/6; `responsive_node_editor_dialog_test.dart` passed 4/4.
- Scoped analysis and formatting passed for the Document Editor and checklist source/test pairs. Interaction callbacks and saved content remain covered by the same suites.
- No browser screenshots were collected for this spacing batch. Overall audit remains NOT signed off.

## Compact flyout and panel overlap - 2026-11-27

- Canvas tool flyouts now close when a compact panel covers the canvas after a viewport resize. Desktop side panels do not suppress the flyout, and panel visibility state is preserved.
- Added a Canvas top-bar regression for opening Shapes & Links beside the Inspector, resizing from 1,440x900 to 390x844, and confirming the compact panel remains visible while the covered flyout closes. The focused suite passed 64 tests.
- Full validation passed: `flutter analyze --no-pub`, repository formatting across 1,044 Dart files, `flutter test --no-pub --coverage` (2,886 passed, 7 environment-guarded skips), local Markdown-link checks, and a release web build with empty Supabase defines. The Wasm dry run succeeded.
- Release Chrome review rendered the empty Canvas shell at 1,440x900 and 390x844. It reported zero console errors or warnings and made no Supabase requests. The browser snapshot exposed Flutter's accessibility placeholder, not the application semantics tree; this review does not cover authenticated states or the full preference matrix.
- The overall UI inventory, route/state coverage, RTL/text-scale/reduced-motion matrix, and physical-device accessibility review remain open. Overall audit remains NOT signed off.

### Shared button and live-region semantics follow-up — 2026-11-27

- The labeled `UiButton` primitive now isolates each named action in its own semantic container. The Appearance settings card no longer needs a panel-specific semantics wrapper; release browser review had already confirmed the heading stays noninteractive and `Change palette` remains a separate button.
- The full suite exposed the cloud status live region absorbing the adjacent `Retry` label. Adding `container: true` to the status node keeps its announcement separate from the retry and dismiss actions. `runtime_bootstrap_test.dart` passed 16/16; the full Flutter suite passed 2,923 tests with 7 environment-guarded skips.
- `flutter analyze --no-pub` reported no issues; formatting checked 1,049 Dart files with no changes. The Python 3.12 worker suite passed 16/16 at 67% coverage using a temporary coverage file; Markdown link checks and checker tests passed, and `git diff --check` found no whitespace errors.
- Regenerated `ui-text-overflow-audit-2026-11-26.txt` from current Dart sources: 122 locations across 58 files. This is still a classification queue, not a defect count.
- Local authenticated QA remains unavailable because Docker is not running at `npipe:////./pipe/kiri`. Only Windows, Chrome, and Edge are connected; no physical Android/iOS screen-reader, Switch Access, magnification, or Canvas gesture check was possible. Overall audit remains **NOT signed off**.

## Capture Inbox full-text access - 2026-11-27

- Text captures now offer a `View full text` action from the existing row menu, including items in Trash. A compact `UiDialog` presents the unchanged saved text in a selectable, scrollable area without expanding every inbox row.
- `capture_inbox_panel_test.dart` passed 10 tests. The new 320x568 fixture verifies the complete saved value, selection support, close action, and scroll viewport bounds.
- Final validation passed: `flutter analyze --no-pub`, repository format check across 1,044 Dart files, and `flutter test --no-pub --coverage` (2,887 passed, 7 environment-guarded skips). Release web build and Wasm dry run passed with empty Supabase defines.
- Release Chrome review rendered the local empty Canvas shell at 1,440x900 and 390x844. The console had zero errors/warnings and the page made no Supabase requests. The browser accessibility snapshot still exposes Flutter's placeholder, not the app semantics tree; the browser review did not open the authenticated Capture Inbox route.
- Full UI inventory, authenticated routes, preference matrix, RTL/text-scale/reduced-motion coverage, and physical-device accessibility review remain open. Overall audit remains NOT signed off.

## Follow-up - 2026-11-27: compact editor icon language

- Replaced emoji used as app controls in the table formula hint, checklist reorder hint, checklist date/assignee metadata, Inspector I/O and priority selectors, and rich-text link formatting. The replacements use shared Material icons or direct text labels; arrow-cap choices now read `Arrow left` and `Arrow right`.
- Checklist metadata icons retain the complete date/name in tooltip and semantics. User reaction emoji and canvas-rendered document symbols remain unchanged because they are interaction/content data, not chrome icon substitutions.
- Added regression assertions for the Inspector link control and checklist metadata/hints. The focused Inspector and responsive Table/Todo suites passed 39 tests together; the complete Flutter suite passed 2,887 tests with 7 environment-guarded skips.
- Full `flutter analyze --no-pub` found no issues. Repository formatting checked 1,044 Dart files with no changes. Release Web build and Wasm dry run succeeded with empty Supabase URL/key defines.
- Inspected the release Web build in an isolated Chrome context at 1,440×900 and 390×844. The local Canvas shell stayed within bounds; there were no console errors/warnings or Supabase requests. Chrome still exposed Flutter's accessibility placeholder instead of the app semantics tree; the existing Wasm storage fallback and deprecated-feature issue remain visible.
- The documented interactive QA script started the local Supabase stack but `flutter run` could not bind to its fixed port 20131 because an existing local Python static server already owned it. The release build was inspected through that existing server. No sign-up or authenticated flow was attempted; the temporary local Supabase stack was stopped afterward.
- Authenticated-route visual review and physical-device assistive technology remain open. Overall status remains NOT signed off.

## Follow-up - 2026-11-27: QA port and compact spacing tokens

- Validated the QA launcher’s early port check with the default port 20131 occupied: it stopped before starting Supabase. Running .\tool\run_flutter_local_qa.ps1 -WebPort 20134 started the local stack without resetting its database and served the Flutter app. The pre-existing server on 20131 was left untouched.
- Isolated Chrome showed the local Canvas shell at 1,440×900 and 500×844. The browser constrained the requested 390 px resize to a 500 px viewport; both inspected sizes stayed in bounds. No runtime errors or Supabase requests appeared. Flutter Web logged its existing viewport-tag replacement warning and Wasm/deprecation notices. No account or auth flow was used; the app server and local Supabase stack were stopped afterward.
- Replaced remaining app-chrome spacing literals in Notes Properties, Table, Inspector, Layers visibility controls, document tabs, workspace rows, video captions, and AI policy with matching AppSpacing tokens. Unscaled token values stayed identical; unsupported 5 px and 10 px gaps now align to the 4 px and 8 px scale.
- Seven focused suites passed: Notes Properties, responsive node dialogs, Canvas top bar, workspace panel, Inspector, AI governance policy dialog, and Canvas surface preview. Scoped analysis found no issues across seven files; formatting reported no changes.
- The text-overflow index remains synchronized at 131 occurrences across 61 files. Authenticated panel states, the full theme/direction/text-scale/reduced-motion matrix, browser magnification, and physical-device assistive technology remain open. Overall status remains NOT signed off.

## Follow-up - 2026-11-27: Home template picker host

- Added a compact Home host fixture that opens the actual TemplatePickerDialog at 320×568, verifies its bounds and template content, closes it, and confirms the project library remains available. It does not select a template or create/open a project.
- The complete home_screen_test.dart suite passed 21 tests. Formatting and scoped analysis passed. The creative-studio UI inventory now distinguishes the verified Home picker entry from the still-uncovered Home wizard and Canvas saved-template caller paths.
- Authenticated route states, the remaining source/fixture matrix, preference combinations, browser magnification, and physical-device assistive technology remain open. Overall status remains NOT signed off.

## Follow-up - 2026-11-27: Notes action target and compact spacing

- Raised the Notes Markdown toolbar row to the shared 44 px minimum hit-target token and added a regression that measures the Bold action target while retaining its text-formatting behavior.
- Replaced matching raw spacing literals in the workspace Note-scope dialog, Todo editor, and active Workspace row with AppSpacing tokens.
- Notes editor, Notes workspace, responsive Table/Todo, and Workspace panel suites passed. Workspace panel auth fixtures now run the 264×320 and 320×480 cases separately, closing each in-memory database before the next test and removing Drift’s duplicate-database warning.
- Repository-wide flutter analyze --no-pub found no issues; formatting passed for the six changed Dart targets. The 131-location ellipsis review, remaining route/state matrix, browser magnification, and real-device accessibility remain open. Overall status remains NOT signed off.

## Follow-up - 2026-11-27: Full-value access in compact previews

- Mermaid validation footer messages, media artifact URLs/paths, column-card descriptions, and paper preset descriptions now expose their complete values while retaining bounded compact layouts. Paper preset descriptions are available in tooltips and screen-reader labels.
- Focused regressions cover all four paths; the four suites passed (17 tests total).
- Repository formatting checked 1,044 Dart files with no changes; `flutter analyze --no-pub` found no issues; `flutter test --no-pub --coverage` passed 2,891 tests with 7 environment-guarded skips.
- These compact-value paths were validated in widget fixtures, not a new browser screenshot pass. Authenticated route states, the full theme/direction/text-scale/reduced-motion matrix, browser zoom, and physical-device assistive technology remain open. Overall review remains **NOT signed off**.

## Follow-up - 2026-11-27: Meeting RTL and large text

- Added a 320-by-568 `MeetingScreen` fixture with RTL direction and 200% text scaling. It checks the inherited accessibility settings, toolbar viewport bounds, participants panel opening, and panel bounds without starting a live session.
- The complete local Meeting widget suite passed 12 tests. This does not cover the authenticated production route, browser/device rendering, or physical assistive technology.
- The follow-up's later full validation (after the Home popover correction below) passed repository-wide analysis, formatting (1,044 Dart files; no changes), and the Flutter suite (2,893 passed, 7 environment-guarded skips). Overall audit remains **NOT signed off**.

## Follow-up - 2026-11-27: Home help popover at large text

- A compact RTL/200% text-scale fixture showed the Workspace help popover's Resume guide action outside the 320-by-480 viewport. The action had rendered at y=835.
- The popover now uses the existing responsive height helper and shared spacing/control tokens, with a bounded scroll view and an isolated controller. This keeps the whole action reachable and avoids sharing the onboarding dialog's primary scrollbar controller.
- The Home library widget suite passed 7/7, including opening the help popover, scrolling to Resume guide, and resuming onboarding at step 1. Repository analysis passed; formatting checked 1,044 Dart files with no changes; the full Flutter suite passed 2,893 tests with 7 environment-guarded skips.
- Worker tests passed 16/16 at 67% coverage; Markdown link unit tests passed 3/3 and local links checked in all three audit documents. The ellipsis index remains synchronized at 131 occurrences across 61 Dart files.
- A read-only local-browser pass captured the Canvas shell at [1440x900](varian_ui_canvas_qa_2026-11-27_desktop.png) and [390x844](varian_ui_canvas_qa_2026-11-27.png). It showed 0 console errors/warnings and no Supabase requests; Flutter Web still exposed its accessibility placeholder instead of the application semantics tree. This pass does not show the Home Help popover or authenticated Home. Authenticated route states, the full preference matrix, occurrence-by-occurrence overflow classification, and physical assistive-technology checks remain open. Overall audit remains **NOT signed off**.

## Follow-up - 2026-11-27: blueprint texture tokens

- Centralized the blueprint paper highlight and shade colors in `AppTokens`; paper texture opacity levels remain mapped to `AppOpacity` and the Varian token files.
- Grid and minimap painters now receive the same texture color snapshot as the reusable paper background. Existing values and rendered appearance remain unchanged.
- A focused test exposed a constant-evaluation error in the legacy `CanvasRenderTokens.light` and `.dark` fallback constructors. Their texture values now reference canonical `AppTokens` constants, keeping the fallback constructors compile-time safe.
- Added regressions for token `copyWith` and `lerp`, app-token mapping, both painter fallbacks, and background repaint when theme texture tokens change. The design-system suite passed 52/52.
- Full validation passed: repository formatting checked 1,044 Dart files with no changes; `flutter analyze` reported no issues; `flutter test --no-pub --coverage` passed 2,895 tests with 7 environment-guarded skips. Worker tests passed 16/16 at 67% coverage; Markdown link checks and tests passed; `git diff --check` reported no whitespace errors.
- No new browser capture was needed because the change preserves rendered colors. The route/theme/direction/text-scale/reduced-motion matrix, authenticated route review, remaining overflow-source classification, and physical-device assistive-technology checks remain open. Overall audit remains **NOT signed off**.

## Release Web review - 2026-11-27

- `flutter build web --release --no-pub` passed with empty Supabase URL/key defines; the Wasm dry run succeeded.
- Inspected the local unauthenticated Canvas shell at [390x844](varian_ui_release_review_2026-11-27_compact.png) and [1440x900](varian_ui_release_review_2026-11-27_desktop.png). The local-service notice stays clear of the bottom tool rail in both sizes; the canvas remains the primary surface.
- Browser console reported 0 errors and 0 warnings. Requests included Flutter CanvasKit from `gstatic` and local app assets; no Supabase request appeared. One informational log reported Flutter Web's Wasm storage fallback.
- The browser accessibility snapshot exposed Flutter's `Enable accessibility` placeholder rather than the app semantics tree. The screenshots show no authenticated project, selected object, or expanded tool panel; they do not close route/state, preference-matrix, or device accessibility review. Overall audit remains **NOT signed off**.

## Local authenticated editor walkthrough - 2026-11-27

- Opened the release build served on loopback in an isolated review context. The disposable local account signup reached `POST /auth/v1/signup` with HTTP 200 and the app returned to `/`. The local session reported an already-confirmed email, while Mailpit remained empty; this environment did not exercise a confirmation-email flow.
- Used Workspace → Create Canvas to open a sample `/project/:projectId` canvas. Added a rectangle through the Shapes tool. The editor showed `LOCAL SAVED`, the selected object in Inspector, and the rectangle in Object Tree. The Layers row stayed visible when locked and displayed a yellow lock marker; the Unlock menu action remained available. The object was unlocked after the review.
- Scrolled the Inspector to verify that lower Stroke controls remain reachable. Browser console reported zero errors. Screenshots of the local project and the selected, locked rectangle are saved at [local project](varian_ui_local_authenticated_project_2026-11-27.png) and [selected object](varian_ui_authenticated_object_2026-11-27.png).
- This confirms local editor and panel behavior only. `LOCAL SAVED` and `COLLAB OFF · 0` were visible; cloud sync and collaboration were not validated. Mailpit had zero messages, so email delivery remains unverified. The browser still exposed only Flutter's accessibility placeholder, not application semantics.
- Signed out of the disposable session, closed the two review tabs, stopped the verified local web servers, and ran `supabase stop` without resetting the local database.
- The overall audit remains **NOT signed off**. Auth email delivery, cloud sync/collaboration, complete route and interaction-state coverage, preference combinations, the remaining 130 truncation occurrences, and physical assistive-technology checks remain open.

### Custom ACP executable wrapping - 2026-11-27

- The custom ACP executable now wraps in the AI options panel instead of being truncated; the regression fixture uses a 340 px panel and verifies the saved provider/path and rendered multi-line text.
- The fixture now loads the same persisted provider and executable preferences as the application. ACP-specific assertions were removed from the unrelated general AI settings test.
- The source index is regenerated at 130 `TextOverflow.ellipsis` occurrences across 61 Dart files. This source inventory is a review queue, not a defect count; overall audit remains NOT signed off.
- Validation passed: `ai_panel_source_test.dart` 21/21; `flutter analyze` clean; `flutter test --no-pub --coverage` 2,896 passed with 7 environment-guarded skips; formatter checked 1,044 Dart files with no changes; worker suite 16/16 at 67% coverage; Markdown links checked in three documents and checker tests passed 3/3; `git diff --check` reported no whitespace errors.

### Auth template showcase fixture - 2026-11-27

- Added direct compact-host coverage for `AuthTemplateShowcase`: a 320×480 fixture scrolls to the fourth card, verifies selection semantics and card bounds, and a 200% text RTL fixture checks the responsive height and viewport containment.
- The focused suite passed 2/2. `docs/creative-studio-ui-inventory.md` now records the direct source-to-fixture link. This closes the standalone showcase geometry gap only; route-wide and device review remain open.

### Home template wizard host fixture - 2026-11-27

- Extended the 320×568 HomeScreen test to open Advanced wizard from the actual starter-template picker, verify wizard dialog bounds and title, cancel back to Home, and confirm no project was created.
- The targeted Home host case passed; scoped analyzer and formatting passed. The inventory now records Home wizard launch coverage while keeping template selection/project creation and Canvas saved-template caller paths open.

### Canvas saved-template host fixture - 2026-11-27

- Added a local 1280×900 Canvas host test with a saved personal template in the in-memory preferences store. It opens Insert Saved Template from the Canvas context menu, checks the picker bounds/content, inserts the template, and verifies resulting canvas nodes.
- The focused host test passed 1/1 and file analysis passed. Inventory records the SavedProjectTemplatePickerDialog caller as covered; ProjectTemplateSaveDialog through CanvasEditorSurface and template selection/project creation from Home remain open.

### Canvas template save caller follow-up - 2026-11-27

- Extended `saved_template_canvas_host_test.dart` with the opposite direction: select a local Canvas node, open Save Selection as Template through the Settings menu, submit the save dialog, and assert the saved template retains the selected node ID.
- The Canvas host suite now covers save and insert caller paths using only local fixture storage. Home starter-template project creation and route-wide device review remain open.

### Route inventory reconciliation and validation refresh - 2026-11-27

- Corrected the router inventory: `/` mounts `GuestCanvasRouteScreen`. `HomeScreen` has direct widget fixtures but no production-router reference, so it is documented as fixture-only; no navigation or product behavior changed.
- Full validation passed: `flutter analyze` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,046 Dart files with no changes; `flutter test --no-pub --coverage` passed 2,900 tests with 7 environment-guarded skips; the isolated worker suite passed 16/16 at 67% coverage.
- Markdown links passed for four documents and the checker suite passed 3/3. `git diff --check` passed for tracked changes; a direct trailing-whitespace scan also passed for the three untracked audit documents.
- The review remains **NOT signed off**. Authenticated route/state and preference matrices, the remaining 129 truncation candidates, browser magnification, and physical screen-reader/switch-access checks remain open.

### Table formula guidance at large text - 2026-11-27

- Removed the two-line ellipsis from the table editor's formula syntax guidance so the full instruction wraps instead of disappearing at large text sizes.
- Added a 320×480, 200% text-scale fixture that scrolls the guidance into view and verifies its wrapped height, dialog containment, and absence of layout exceptions.
- A source-context sweep inspected the queued occurrences, separating bounded authored-content/chart previews from compact controls and status text; ellipsis alone is not counted as a defect. The 320×480, 200% text-scale fixture verified the full formula instruction wraps and stays within the dialog.
- Full validation passed after the UI change: `flutter analyze` found no issues; formatting checked 1,046 Dart files with no changes; `flutter test --no-pub --coverage` passed 2,901 tests with 7 environment-guarded skips. The source index matches 129 of 129 live occurrences across 60 Dart files.
- Markdown links passed for four documents; the checker suite passed 3/3. `git diff --check` passed for tracked changes, and the three untracked audit documents passed a direct trailing-whitespace scan. The audit remains **NOT signed off** pending the full route/state/preference matrix and physical accessibility review.

### UiSwitch semantics consolidation - 2026-11-27

- The Settings accessibility semantics review found the label exposed separately from the switch. The switch node did not carry the label or its toggled state. Source review also found Inspector switches whose visible labels were sibling widgets, outside `UiSwitch`'s semantics subtree.
- `UiSwitch` now exposes one labeled semantics node with hint, enabled state, toggled state, and tap action. It excludes duplicate child semantics while retaining the visible label tap target and switch keyboard handling. Text labels are derived when possible, explicit `semanticsLabel` values cover sibling-label rows, and a debug assertion rejects controls without a readable name.
- Added semantics regressions for one named non-button switch, initial and updated toggle state, semantics activation, label tapping, and sibling-label de-duplication. Six focused suites passed 61 tests. Full validation passed: analyzer clean; formatting checked 1,047 Dart files with no changes; Flutter tests passed 2,903 with 7 environment-guarded skips; worker tests passed 16/16 at 67% coverage; Markdown links and the link-checker tests passed.
- This test does not establish physical screen-reader or Switch Access conformance. Browser/device semantics review and the overall route, theme, direction, large-text, and reduced-motion audit remain open; overall status stays **NOT signed off**.

### Settings Accessibility route semantics - 2026-11-27

- Reviewed the Settings Accessibility route in a local Flutter debug build at 1440×960 with Supabase URL/key defines empty. The six controls and local-services status notice fit without overlap.
- Added a route-level regression to `test/features/settings_screen_test.dart`. It verifies that all six accessibility options retain one visible label and expose one enabled, named toggle semantic node with a tap action.
- The focused route-level test passed 1/1. `UiSwitch` primitive coverage still verifies toggled-state changes and direct semantic activation.
- Final regression validation passed: `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,047 files with no changes; `flutter test --no-pub --coverage` passed 2,904 tests with 7 environment-guarded skips.
- Flutter Web's browser snapshot exposed only the `Enable accessibility` placeholder, not the app semantics tree. Browser-tree and physical screen-reader/Switch Access behavior remain unverified. The overall audit remains **NOT signed off**.

### Backend connection status wrapping — 2026-11-27

- Backend connection feedback now wraps the complete validation message instead of truncating it after two lines. The compact status surface retains its live-region announcement and shared spacing tokens.
- Added a 320×640 local fixture using isolated configuration and an invalid local URL. It runs the connection check, verifies the complete message is visible, and checks for layout exceptions without contacting an external service.
- The full `home_library_widgets_test.dart` suite passed 8 tests. Repository `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,047 Dart files with no changes.
- Regenerated the text-overflow source index from current source: 128 `TextOverflow.ellipsis` occurrences in 59 Dart files. This is a review queue, not a defect count. The overall route/state, browser magnification, preference-matrix, and physical accessibility review remains open.


### Final validation — 2026-11-27

- `flutter analyze --no-pub`: no issues. `dart format --output=none --set-exit-if-changed lib test tool`: 1,047 Dart files checked, 0 changes.
- `flutter test --no-pub --coverage`: 2,905 passed, 7 environment-guarded skips. The isolated worker suite passed 16 tests at 67% coverage using the repository's Python 3.12 environment.
- Markdown-link checks passed for the three audit documents; the checker suite passed 3/3. `git diff --check` and the direct audit-document whitespace check passed.
- Overall audit remains **NOT signed off**. Authenticated route/state coverage, the full theme/direction/text-scale/reduced-motion matrix, browser magnification, and physical screen-reader/Switch Access review remain open.

### Live semantics and compact AI controls - 2026-11-27

- An isolated local Flutter Web session at 929×925 exposed the application semantics tree after enabling Flutter accessibility. The AI prompt panel, top bar, tool rail, zoom controls, and local-service notice had named controls; the notice stayed clear of the panel and canvas tools. Screenshot: [AI prompt panel after the accessibility pass](../artifacts/varian-ai-panel-post-fix-2026-11-27.png).
- Live semantics measurements found the AI model, design-mode, and context selectors at 23 px high. Their shared child now enforces `AppControlSize.extraSmall` (28 px), matching `MASTER.md` and `tokens.json`. Browser measurements after the change were 185×28, 70×28, and 81×28; the focused AI suite includes a token-based regression.
- The cloud bootstrap notice exposed its visible sentence twice because its live-region label repeated the child `Text`. Removed the redundant explicit label. `runtime_bootstrap_test.dart` now asserts one sentence and retains the live-region flag.
- Focused bootstrap and AI suites passed 37 tests; `flutter analyze --no-pub` found no issues; the full Flutter suite passed 2,905 tests with 7 environment-guarded skips. Repository formatting checked 1,047 Dart files with no changes.
- The isolated Python 3.12 worker suite passed 16/16 at 67% coverage. Markdown links passed for four documents; the link-checker suite passed 3/3; `git diff --check` and the audit-document whitespace check passed.
- The deterministic state matrix passed 60 tests on each of VM, Chrome, and Windows (180 platform runs) for unavailable, retry, offline, accessibility, and recovery states. Report: [state matrix](../output/state-matrix/20261127T043212Z/matrix.md).
- Browser review recorded zero console errors and one Flutter Web viewport-replacement warning. Network review saw the CanvasKit runtime from `gstatic` plus local assets, with no Supabase request. The QA server and isolated browser were closed afterward.
- The full route/state and preference matrices, browser magnification, occurrence-by-occurrence text-overflow review, and physical screen-reader/Switch Access checks remain open. Overall audit remains **NOT signed off**.

### AI provider picker full-value tooltip - 2026-11-27

- The compact AI Assistant provider control clips long model names for layout. Its tooltip now includes the selected model name followed by the picker action, retaining full-value access without widening the control or changing provider selection.
- `ai_panel_source_test.dart` verifies the full tooltip with a long configured model string. The focused AI panel suite passed 22 tests; scoped analyzer and formatter checks for the changed Dart targets passed.
- This closes one label-access gap only. The 128-occurrence text-overflow review queue and broader route/state/accessibility verification remain open; overall audit remains **NOT signed off**.

### Canvas precision guide labels - 2026-11-27

- User-entered precision guide labels retain the existing one-line compact row and now expose the full value through a tooltip when the label is clipped.
- Added a long-label local fixture. The AI panel and Canvas precision focused suites passed 26 tests; scoped analyzer and formatter checks passed for all four changed Dart targets.
- This closes one compact metadata label gap only. The remaining ellipsis queue, complete route/state preference matrix, browser magnification, and physical assistive-technology review remain open.

### Full validation refresh - 2026-11-27

- `flutter analyze --no-pub` reported no issues. `dart format --output=none --set-exit-if-changed lib test tool` checked 1,047 Dart files with no changes.
- `flutter test --no-pub --coverage` passed 2,907 tests with 7 environment-guarded media-codec skips. The Python 3.12 worker suite passed 16 tests at 67% coverage.
- Markdown links passed for `AGENTS.md` and both UI audit documents; Markdown checker tests passed 3/3. Tracked diff checks and whitespace checks for the untracked audit documents passed.
- No new browser/device screenshots were captured in this validation pass. The source queue remains at 128 ellipsis occurrences across 59 Dart files. Full route/state and preference matrices, browser magnification, and physical screen-reader/Switch Access checks remain open; overall audit remains **NOT signed off**.

### Notes Import and release visual review — 2026-11-27

- `notes_import_dialog_test.dart` covers the import preview at 320×480 and 200% text scale, including scrolling and footer reachability; all 3 tests pass.
- Latest validation: `flutter analyze` reported no issues; `flutter test --no-pub --coverage` passed 2,908 tests with 7 environment-guarded skips; repository formatting checked 1,047 Dart files with no changes. The Python 3.12 worker suite passed 16/16 at 67% coverage. Markdown links and checker tests (3/3) passed.
- A release web build with empty Supabase defines succeeded in 86.7 seconds, including the Wasm dry run. Isolated Chrome review covered Canvas at 1,440×900 and 390×844, then opened the Layers/Object Tree panel, the empty Inspector state, and AI prompt panel. No app console errors or Supabase requests appeared; Flutter logged its Wasm storage fallback and one deprecated-feature notice.
- The run exercised only the local guest Canvas. Authenticated/live service routes, full route and preference coverage, all 128 ellipsis candidates, browser magnification, and physical screen-reader/Switch Access review remain open. Overall audit remains **NOT signed off**.



### Compact Column editor viewport follow-up - 2026-11-27

- At 320x480, the Column Card editor now lets the complete WIP summary wrap without ellipsis. Its filter actions stay in one compact row with horizontal scrolling, keeping the dialog usable on a short viewport.
- The focused responsive suite passed 4/4. It checks the full summary, absence of overflow, horizontal filter scrolling, and reachability of Batch Add.
- Regenerated the text-overflow source index from current Dart source: 127 TextOverflow.ellipsis occurrences across 59 files; the index matches the source exactly. This is a review queue, not a defect count.
- The subsequent full Flutter suite passed 2,909 tests with 7 environment-guarded skips. Overall audit remains **NOT signed off** pending complete route/state and preference coverage, browser magnification, remaining truncation review, and physical accessibility review.


### Validation refresh after compact editor follow-up - 2026-11-27

- `flutter analyze --no-pub` reported no issues. `dart format --output=none --set-exit-if-changed lib test tool` checked 1,047 Dart files with no changes.
- `flutter test --no-pub --coverage` passed 2,909 tests with 7 environment-guarded skips.
- The repository `.venv` Python 3.12.13 worker suite passed 16 tests at 67% coverage.
- Markdown links passed for four documents; Markdown checker tests passed 3/3. `git diff --check` and direct whitespace checks for the three audit documents passed.
- The source index matches 127 `TextOverflow.ellipsis` occurrences across 59 Dart files.
- Overall audit remains **NOT signed off**. Browser magnification, complete authenticated route/state and preference coverage, occurrence-by-occurrence ellipsis review, and physical screen-reader/Switch Access checks remain open.
### Column Card metadata reflow and semantics - 2026-11-27

- Long assignee names and tags in the compact Column Card editor now wrap within their bounded rows instead of using ellipsis. Due date, assignee, and tag values each expose one descriptive semantics label; decorative row content is excluded to avoid duplicate announcements.
- Added a 320x480 fixture with long user-entered values. It verifies both values wrap, their full semantics labels are present, and layout reports no exception. The focused responsive suite passed 5/5; `flutter analyze --no-pub` reported no issues.
- Regenerated the source index: 127 `TextOverflow.ellipsis` locations across 59 Dart files. Canvas accounts for 39 current locations. This is a review queue, not a defect count; the other candidates remain under review.
- Overall audit remains **NOT signed off** pending the full route/state and preference matrix, remaining truncation classification, browser magnification, and physical accessibility checks.
### Full validation refresh after metadata accessibility update - 2026-11-27

- flutter analyze --no-pub found no issues. dart format --output=none --set-exit-if-changed lib test tool checked 1,047 Dart files with no changes.
- flutter test --no-pub --coverage passed 2,910 tests with 7 environment-guarded skips. The Column Card responsive suite passed 5/5; localization coverage passed 1/1.
- The repository .venv Python 3.12.13 worker suite passed 16 tests at 67% coverage. Markdown links passed for four documents; Markdown checker tests passed 3/3.
- The text-overflow index matches 127 current locations across 59 Dart files (39 in Canvas). Tracked diff checks and direct audit-document whitespace checks passed.
- Overall audit remains NOT signed off. The complete route/state and preference matrix, remaining truncation classification, browser magnification, and physical screen-reader/Switch Access review remain open.

### Document Editor host paths and compact header - 2026-11-27

The Canvas double-click and Inspector action now have host regressions that open Document Editor, rename and save the original node, and return to the calling surface. While building these checks, the 1280 px desktop header exposed a Save & Close action clipped beyond the visible area. The editor now keeps Back, Save, and Save & Close inline below 1600 px; page settings, theme, and export use the shared compact actions menu, labeled for Document Editor. Existing save callbacks and Delta content are unchanged.

The combined Document Editor host/responsive suites passed 9 tests. A 320×360 fixture at 200% text scale verifies the Paper Settings orientation controls reflow and no longer overflow by 5.6 px. Canvas top-bar coverage passed 64 tests, including compact-menu motion and accessibility regressions. Full validation passed: Flutter analysis found no issues; formatting checked 1,048 Dart files with no changes; the full Flutter suite passed 2,913 tests with 7 environment-guarded skips; and the Python worker suite passed 16 tests at 67% coverage. Markdown links passed for four documents and checker tests passed 3/3. The audit remains open for other feature host paths, route/state and preference coverage, browser magnification, the remaining overflow candidates, and physical screen-reader/Switch Access review.

### Flutter Web viewport magnification mitigation - 2026-11-27

Flutter 3.44.8 replaces the permissive index viewport with `maximum-scale=1.0, user-scalable=no`. Added `web/viewport_zoom.js` before Flutter bootstrap to remove those engine-injected restrictions, plus a regression that checks script ordering and the zoom policy. In the release build, browser inspection confirmed the runtime viewport is `width=device-width, initial-scale=1.0`. At 390×844, document width stayed 390 px and the Inspector opened as a bounded bottom sheet; the browser console reported zero errors. Screenshots: [desktop Canvas](../artifacts/varian-release-desktop-zoom-2026-11-27.png), [compact Canvas](../artifacts/varian-release-mobile-2026-11-27.png), and [compact Inspector](../artifacts/varian-release-inspector-narrow-2026-11-27.png).

`flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,049 Dart files with no changes; the full Flutter suite passed 2,914 tests with 7 environment-guarded skips; release Web build and Wasm dry run succeeded; and `node --check web/viewport_zoom.js` passed. The metadata change is a mitigation, not sign-off: actual browser magnification and Canvas pointer/drag behavior still need a real touch-device check. Overall audit remains **NOT signed off**.

### Compact More Tools flyout layering - 2026-11-27

- The 390x844 release review showed the More Tools flyout painting beneath zoom/minimap controls. Reordered the Canvas overlay stack so the toolbar flyout paints above those controls while focus mode and inline editors retain their foreground order.
- Added an `elevated` surface role to `AppFloatingBar` and applied it to tool flyouts. Blueprint menus now use `AppTokens.panelElevated`, keeping controls behind the menu from bleeding through while the dock retains its translucent token.
- Added a Canvas regression that taps the overlapping zoom control while More Tools is open, verifies the zoom popup stays closed, then selects Embed Media. Added a design-system test for the elevated Blueprint token. Both focused suites passed 120 tests.
- Release Web rebuild passed in 80.2 seconds, including the Wasm dry run. Local Chrome review at 390x844 confirmed the menu heading and section labels remain legible over the zoom/minimap area. Screenshot: [More Tools overlay](../artifacts/varian-release-more-tools-overlay-2026-11-27.png).
- `flutter analyze --no-pub` found no issues; formatter checked 1,049 Dart files with no changes; Python worker tests passed 16/16 at 67% coverage. The full Flutter suite passed 2,918 tests with 7 environment-guarded skips after this final surface-token change.
- The overall audit remains **NOT signed off** pending route/state and preference matrices, remaining ellipsis classification, actual touch magnification/Canvas gestures, and physical screen-reader/Switch Access review.

### AI job capability label access - 2026-11-27

- AI job history keeps capability labels on one compact line and now exposes the full label in a tooltip when the text is clipped. The row width and layout remain unchanged.
- Added a widget regression with a completed `Text → Image (Configured Image Provider)` job. The focused AI panel suite passed 23/23.
- Full validation passed: `flutter analyze --no-pub` reported no issues; formatter checked 1,049 Dart files with no changes; `flutter test --no-pub --coverage` passed 2,920 tests with 7 environment-guarded skips; and the Python worker suite passed 16 tests at 67% coverage.
- Refreshed the source index: 127 `TextOverflow.ellipsis` occurrences across 59 Dart files. This is a review queue, not a defect count.
- Audit remains **NOT signed off**. Full route/state and preference coverage, candidate-by-candidate truncation review, real touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access checks remain open.

### Onboarding inventory reconciliation - 2026-11-27

- Compared the Home and Onboarding inventory entry with current fixtures. The entry was stale: `home_library_widgets_test.dart` already exercises Help → Resume, including a 320×480 RTL viewport at 200% text scale, dialog bounds, and persisted resume state.
- Corrected `docs/creative-studio-ui-inventory.md` to reflect that evidence. The combined Home Help and Onboarding suites passed 11 tests.
- Automatic first-run display remains unverified because `HomeScreen._maybeShowOnboarding` exits under the Flutter test runtime. The audit remains open for the remaining route/state, text-overflow, and device accessibility work.

### Onboarding production-host audit - 2026-11-27

- Source-to-route comparison found a stronger gap: `lib/main.dart` mounts Guest Canvas at `/`, redirects `/library` to `/`, and never references `HomeScreen`. Its automatic onboarding trigger therefore has no current GoRouter host. I recorded this in the UI inventory and audit without changing the route contract.
- Existing Help → Resume and standalone onboarding tests passed 11/11 together. A browser-host fixture attempt produced no test result after three minutes; the headless runner stayed active without progress and was stopped. This is inconclusive, not a pass.
- Automatic first-run behavior and the intended production host remain open product/runtime gaps. The overall audit remains **NOT signed off**.

### Auth template showcase heading reflow - 2026-11-27

- The Auth template showcase heading now wraps at large text instead of clipping. Its container uses content height with the existing 94 px compact and 124 px regular minimums; the preview stays reachable under the full heading.
- A 320×480 RTL fixture at 200% text scale asserts full heading text, in-bounds content, and no layout exception. Allowing the heading to wrap first exposed an 8 px overflow; the content-sized column resolves it.
- The Auth screen and showcase suites passed 21 tests. `flutter analyze --no-pub` reported no issues; repository formatting checked 1,049 Dart files with no changes.
- Regenerated the source index: 126 `TextOverflow.ellipsis` occurrences across 59 Dart files, including 3 in Auth. This remains a review queue, not a defect count.
- Overall audit remains **NOT signed off** pending the remaining route/state, truncation, and physical accessibility reviews.

### Blueprint token consistency follow-up - 2026-11-27

- Verified that the current dialog radius remains 10 px in `MASTER.md`, `tokens.json`, and the runtime `AppRadius.dialog` token. Shared dialogs and bottom sheets reference that token.
- Corrected two stale inventory statements that said 12 px, and added a design-system assertion for the documented 10 px value.
- Reviewed the existing desktop and narrow Canvas release captures: the toolbar, minimap, and local-service notice stay in bounds. No new browser build or capture was needed for this test-only token assertion.
- The full Flutter suite passed 2,920 tests with 7 guarded skips before the assertion was added. The focused design-system suite passed 54 tests afterward; scoped analysis and formatting checks passed. The overflow index matches 126 occurrences in 59 files.
- Remaining audit gaps: authenticated route states, the complete theme/direction/text-scale/reduced-motion matrix, candidate-level truncation review, touch-device Canvas behavior, and physical screen-reader/Switch Access checks.

### Document Editor surface token follow-up - 2026-11-27

- Replaced the document paper preview's raw 6 px border radius with `AppRadius.control`; the visual geometry stays unchanged. Added a local widget assertion for the actual page surface.
- Kept Quill text styling, document theme colors, paper dimensions, and authored content in the document layer. The style scan's other matches were content/painter palettes, transparent placeholders, operational timeouts, the toast lifetime, and a 2 px custom icon detail.
- Responsive Document Editor tests passed 7/7 and Canvas/Inspector host tests passed 2/2. Scoped analysis and formatter checks passed. The source overflow index still matches 126 occurrences across 59 Dart files.
- App-wide source-to-fixture, theme/preference, and physical accessibility review remains active.

### Literal-style scan scope - 2026-11-27

- The Flutter font-bundling scan passed. The generic raw-style gate still reports intentional authored-renderer colors/geometry plus operational timeout and timer values, so its nonzero exit is not treated as an app-chrome defect count.
- The presentation sweep found 142 matches across 31 files, including `Colors.transparent` and authored preview palettes. The one confirmed shared-surface radius mismatch was routed through `AppRadius.control`; other matches remain a classification queue. The full raw-style audit is still open.

### Auth truncation queue follow-up - 2026-11-27

Reviewed the three Auth occurrences in the source index. App title and template name/category all expose the full value in tooltips; existing Auth fixtures cover template names/categories. This closes the Auth group only. The remaining index entries still need classification.

### Shared token scale regression - 2026-11-27

`design_system_test.dart` now asserts the documented values for spacing, radius, borders, icon sizes, overlay bounds, opacity, typography, controls, and motion. Its 54 tests passed after the assertion update; scoped analysis and format checks passed. The full Flutter suite previously passed 2,920 tests with 7 guarded skips; recent token and Document Editor updates were verified by their focused suites.

### Blueprint elevated-surface color alignment - 2026-11-27

The Blueprint elevated panel now uses opaque `#12246B`, matching `MASTER.md` and `tokens.json`; runtime had previously supplied 96% opacity. Added brand-color and elevated-surface assertions. Design-system tests passed 55/55, scoped analysis passed, and formatting reported no changes. No browser capture was made for this small color-token correction; the complete visual matrix remains open.

### Release Canvas visual review and full regression - 2026-11-27

- Opened the latest release Web/Wasm-dry-run build in an isolated local browser session. A rectangle created on Canvas was present in Object Tree and its fields appeared in Inspector with both panels open at 1,440×960. The Inspector starts directly below its header and its long property list scrolls. At 390×844, it becomes a scrollable bottom sheet; `document.documentElement.scrollWidth` stayed 390 and browser console errors were 0. Settings Overview also reflowed to stacked navigation and a content card at 390×844 with document width 390. The 1,024×768 layout retains both panels and provides a narrower Canvas; no physical touch-device behavior was inferred from these resize checks.
- Flutter Web semantics exposed 61 named button roles and 2 named switches in the selected Canvas state, with no duplicate names in those roles. This is browser-tree evidence only, not physical screen-reader or Switch Access verification.
- Captures: [desktop panels](../artifacts/varian-ui-audit-desktop-panels-2026-11-27.png), [compact Inspector](../artifacts/varian-ui-audit-mobile-inspector-2026-11-27.png), [compact Settings Overview](../artifacts/varian-ui-audit-settings-mobile-2026-11-27.png).
- The first full run exposed six stale Blueprint golden images after token alignment. Regenerated only the matching AI Mask Editor, Auth, Home, Canvas workspace, and Settings baselines. The affected suites passed 66 tests; the subsequent full run passed **2,921 tests with 7 environment-guarded skips**. Analyzer reported no issues and formatting checked 1,049 Dart files with no changes.
- Audit remains **NOT signed off** pending authenticated route/state and preference-matrix review, occurrence-level truncation classification, touch-device browser magnification/Canvas gestures, and physical screen-reader/Switch Access checks.

### Settings RTL and Appearance semantics - 2026-11-27

- At 390×844, Settings Appearance stays within the viewport with Force right-to-left layout and Larger text enabled. The screenshot is [Settings Appearance in RTL with larger text](../artifacts/varian-ui-audit-settings-rtl-large-text-2026-11-27.png); browser preference switches were restored after capture.
- The first release browser tree had combined the Appearance heading, description, palette value, and Change palette action into a single 374×209 button. The rebuilt release tree now exposes the card as a group and Change palette as a separate 135×44 button. The heading has no button role; activating it leaves the dialog closed, while activating the button opens it.
- Rebuilt Web with empty Supabase defines and verified zero console errors or warnings and no Supabase requests. Recaptured the latest build at 390×844 with RTL and Larger text enabled; content remains in bounds. Restored both browser preference switches after capture.
- `flutter test --no-pub test/features/settings_screen_test.dart` passed 19/19. `flutter analyze --no-pub` reported no issues. Dart formatting reported no changes. This browser and widget evidence covers the Appearance surface only.
- The complete `flutter test --no-pub` run passed 2,922 tests with 7 environment-guarded skips.
- Route/state reconciliation, the complete preference matrix, 126 truncation candidates, browser magnification and Canvas gestures on touch hardware, and physical screen-reader/Switch Access checks remain open. This work does not sign off the overall audit.

### Mermaid preview diagnostic semantics - 2026-11-27

- Mermaid preview errors can be visually clipped to three lines. The preview's accessible label now includes the full diagnostic when no SVG is available; the compact visual layout and rendering flow are unchanged.
- Added a 220x120 widget regression with a 360-character parse diagnostic. It verifies the full message remains in the semantics node, the visible message stays bounded to three lines, and layout reports no exception. `mermaid_node_preview_test.dart` passed 9/9.
- Final validation: `flutter analyze --no-pub` passed with no issues; formatting checked 1,049 Dart files with no changes; `flutter test --no-pub --coverage` passed 2,924 tests with 7 environment-guarded skips. The source truncation index remains exact at 122 occurrences across 58 Dart files.
- Route/state and preference coverage, remaining truncation classification, authenticated local QA, browser magnification and Canvas gestures on touch hardware, and physical screen-reader/Switch Access checks remain open. Overall audit remains **NOT signed off**.

### Chart touch-label semantics - 2026-11-27

- The compact chart touch label remains visually capped at two lines, but its `IgnorePointer` subtree now preserves a dedicated semantics node with the full selected category and value. Chart pointer handling and visual bounds remain unchanged.
- Extended the chart widget regression to assert the complete selected value through the rendered semantics tree. The focused chart suite passed 10/10.
- Final validation after the Mermaid and chart changes: `flutter analyze --no-pub` passed with no issues; formatting checked 1,049 Dart files with no changes; `flutter test --no-pub --coverage` passed 2,924 tests with 7 environment-guarded skips. The source truncation index still matches 122 occurrences across 58 Dart files.
- The overall audit remains **NOT signed off** pending route/state and preference coverage, remaining truncation classification, authenticated local QA, touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access checks.

### PDF compact navigation and complete quote access - 2026-11-27

- On compact widths, the PDF navigation panel now floats over the document viewport with a dismissible scrim. Opening it no longer squeezes the page renderer into the remaining 80 px; tapping outside closes the panel.
- PDF text-comment quotes now wrap and scroll in their dialog instead of ending after five lines. The original quote and comment actions remain unchanged.
- Added a 320×480 regression that verifies the viewport stays full-width, the sidebar remains in bounds, the scrim dismisses, and a long quote scrolls without truncation. `pdf_viewer_screen_test.dart` passed 11/11.
- Regenerated `ui-text-overflow-audit-2026-11-26.txt` from current Dart sources. It now matches exactly: 121 occurrences across 58 files, down from 122 after removing the quote's visual truncation.
- Final validation: `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,049 files with no changes; `flutter test --no-pub --coverage` passed 2,925 tests with 7 environment-guarded skips. The worker suite passed 16 tests at 67% coverage, four Markdown documents passed link checks, and the link-checker suite passed 3/3.
- `docker info` still cannot connect to `npipe:////./pipe/kiri`, so isolated authenticated local QA remains unavailable. The route/state and preference matrices, remaining occurrence-level text review, browser magnification/touch Canvas behavior, and physical screen-reader/Switch Access checks remain open; the overall audit is **NOT signed off**.

### Router inventory reconciliation - 2026-11-27

- Recounted the current `lib/main.dart` registry: it contains 21 `GoRoute` patterns (lines 214–394), including the Notes route family and the Capture route. The inventory's earlier 11-route count described an older snapshot and is no longer current.
- Replaced the stale route table with all 21 patterns and a per-route verification boundary. Production-router smoke, direct local widget fixtures, redirects, and authenticated/live routes are labeled separately. The Capture host is now covered; authenticated `canvas/save` and production Notes builders remain unverified. Direct surface fixtures do not count as route-host evidence.
- Corrected the record that `HomeScreen` is not the `/` route: `/` mounts `GuestCanvasRouteScreen`, `/library` redirects to `/`, and Home is covered only by direct fixtures.
- Added a production-router Capture Inbox host assertion using the existing in-memory repository fixture. Added production auth-redirect checks for all seven Notes route patterns, including retention of safe `projectId` values and removal of the unapproved `anchor` query from `returnTo`.
- Both route suites passed; `flutter analyze --no-pub` passed; repository formatting checked 1,049 Dart files with no changes; the full `flutter test --no-pub --coverage` suite passed **2,925 tests with 7 environment-guarded skips**. Markdown local-link checks passed for the updated inventory and progress documents.
- Classified the 11 AI-panel overflow candidates in `lib/features/ai/presentation/ai_panel.dart` and `ai_workflow_dialogs.dart`: dynamic model, attachment, source, prompt, capability, assistant-mode, and artifact-reference values expose full text through tooltips or their selection menu; the `AI AGENT`/`AI CREATIVE ENGINE` line is fixed branding; the terminal sign-in title retains its complete method string in the text semantics even when its narrow visual line is shortened. This source pass found no confirmed loss of the full value. The global index remains exact at 121 occurrences across 58 Dart files.
- No production UI or business logic changed in this pass; only route tests and audit documents changed. The audit remains **NOT signed off**; remaining route/state and preference matrices, candidate-level truncation review, authenticated local QA, touch-device Canvas behavior, and physical assistive-technology review still require evidence.

### Export queue and overflow review - 2026-11-27

- Reviewed 19 current overflow sites across branding, Auth, Assets, Home, Capture Inbox, Templates, Export, and History. Full-value paths exist for dynamic project/title/source/description values; Capture previews are intentional summaries with an existing `View full text` path. Fixed brand labels remain concise presentation text.
- The Export Queue preset label was the one confirmed gap in this batch. It now has a tooltip containing the complete preset name; the 5-test `export_queue_dialog_test.dart` suite passed, scoped analysis passed for the widget/test pair, and formatting reported no changes.
- The full suite result (2,925 pass; 7 guarded skips) predates the Export Queue and Color Picker tooltip changes; focused suites passed 5/5 and 2/2.
- Candidate-level review is complete: dynamic labels/statuses retain a tooltip or full semantics value; fixed UI labels are concise presentation text; chart, media, and Canvas content is bounded preview text with an edit/detail path. Three gaps found in this scan now have full-value tooltips.
- Full `flutter analyze --no-pub` and repository formatting passed after the Export Queue and Color Picker changes; format checked 1,049 files with no changes. Local links checked in the updated audit documents.
- The audit remains **NOT signed off** pending authenticated route/state and complete preference matrices, local authenticated QA, touch-device Canvas behavior, and physical assistive-technology checks.

### Compact canvas notice and palette review - 2026-11-27

- On narrow layouts, the cloud-service notice now uses a shorter visible label while retaining its full message in semantics and the tooltip. Diagram and chart tool cards can grow with scaled text instead of overflowing their fixed height.
- Added regression coverage for the notice and floating tools at 390×480 with 2× text, and corrected the RTL toolbar-order assertion. Four focused suites passed 103/103.
- Browser smoke review showed the notice clear of the canvas toolbar and minimap at 500×480; the browser console had no errors. The exact 390×480 and 2× text case is covered by widget tests.
- Latest validation: `flutter analyze --no-pub` passed; formatting checked 1,049 Dart files with no changes; the full Flutter suite passed 2,930 tests with 7 environment-guarded skips. The Python worker suite passed 16/16 at 67% coverage, Markdown checks passed, and Web release plus Wasm dry-run builds succeeded with empty Supabase configuration.
- Authenticated local QA remains unavailable because Docker cannot connect to `npipe:////./pipe/kiri`. Route/state and preference matrices, touch-device Canvas gestures and magnification, and physical screen-reader/Switch Access checks remain open. The overall audit remains **NOT signed off**.

### Accessibility preferences route integration - 2026-11-27

- Added production-router fixtures that open Settings from `CreativeCanvasApp`, toggle all six accessibility controls, verify their effects in the active `MediaQuery`, `Directionality`, theme tokens, and focus strategy, select all six palettes, and read back persisted settings.
- The fixture exposed a Flutter scheduler assertion when `AppAccessibilityScope` changed `FocusManager.highlightStrategy` during a frame update. Focus strategy changes and restoration now run post-frame; a revision guard drops stale updates after rapid changes or disposal.
- The two new route tests passed 2/2; the runtime accessibility scope suite passed 3/3. `flutter analyze --no-pub` passed; repository formatting checked 1,049 Dart files with no changes; the full `flutter test --no-pub --coverage` suite passed **2,931 tests with 7 environment-guarded skips**.
- This covers the Settings accessibility controls in the production app shell, not every route/theme/direction/motion combination. Route-host reconciliation, broader preference matrix, authenticated local QA, touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access checks remain open. Overall audit remains **NOT signed off**.

### Compact Canvas flyout RTL follow-up — 2026-11-27

The production Settings route test now enables RTL, larger text, high contrast, and reduced motion before opening the Canvas Diagrams and Charts flyouts at 390×480. It exposed a compact Diagrams panel positioned past the right edge in RTL. `CanvasToolbar` now derives the compact anchor from the visual RTL category order and centers the palette on the actual category position. The focused route suite passed 2/2.

Final validation passed: `flutter analyze --no-pub` found no issues; formatting checked 1,049 Dart files with no changes; the full Flutter suite passed 2,931 tests with 7 environment-guarded skips; and the Python 3.12 worker suite passed 16 tests at 67% coverage. Markdown links and the checker tests passed. The release Web build and Wasm dry run succeeded with empty Supabase configuration. An isolated browser review checked the Canvas at 1,440×900 and 500×480; the browser would not resize below 500 px, while the 390×480 widget fixture verifies compact panel bounds.

Docker and the existing local Supabase stack were available. The documented debug launcher reused that stack without reset and started on a separate port, but the Flutter page stayed blank while DDC logged that it was loading 1/2 scripts. No disposable account was created; the task's Flutter process and tab were stopped, and existing QA sessions and Supabase services were left untouched. The Impeccable CLI does not expose `audit` or `critique`; the native Flutter audit and critique rubrics were applied manually.

The overall audit remains **NOT signed off** pending authenticated route QA, complete route/state and preference matrices, touch-device browser magnification and Canvas gestures, and physical screen-reader/Switch Access review.

### Final compact flyout RTL anchor correction - 2026-11-27

- Corrected the compact Diagram/Chart flyout anchor in RTL to calculate from the dock's physical right edge, including navigation controls and the separator. The previous logical-order estimate placed the palette center 4 px off target at 390 px width.
- The production Settings route regression opens both flyouts at 390x480 with RTL, larger text, high contrast, and reduced motion enabled. It checks palette bounds and center alignment. The focused route suite passed 2/2.
- Full validation passed: `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,049 files with no changes; `flutter test --no-pub --coverage` passed 2,931 tests with 7 environment-guarded skips. The focused route suite and analyzer were rerun after formatting.
- Rebuilt the Web release with empty Supabase URL/key defines and a successful Wasm dry run. A 390×480 browser check showed the current Canvas shell within the viewport, with no console errors or Supabase requests. The RTL flyout's exact center and bounds remain verified by the production-route widget fixture; this browser state was the empty guest canvas.
- This layout fix does not close the full app audit. Authenticated route QA, complete route/state and preference matrices, touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access review remain open. Overall audit remains **NOT signed off**.

### Shared token parity continuation - 2026-11-27

- Mapped ThemeData text sizes to named `AppTypography` values, added compact metadata and progress-indicator tokens, and removed unused `AppMotion.swift`/`swiftCurve` values.
- Added layout-grid, border, elevation, stagger-step, and easing values to `tokens.json`; documented the same values in `MASTER.md`.
- Added a regression contract comparing blueprint colors, design-file dimensions, motion values, and Material text-theme sizes with runtime tokens. Added a rendered progress-indicator size and stroke check; alpha rounding is allowed a one-channel tolerance.
- Validation passed: design-system suite 56/56; `flutter analyze --no-pub` found no issues; repository formatting checked 1,049 Dart files with no changes; `flutter test --no-pub --coverage` passed 2,933 tests with 7 environment-guarded skips; the Python 3.12 worker suite passed 16 tests at 67% coverage; Markdown links passed for five documents, checker tests passed 3/3, and `git diff --check` passed.
- The route/state and preference matrices, authenticated local QA, touch-device Canvas/magnification checks, and physical screen-reader/Switch Access remain open; the audit remains **NOT signed off**.

### Typography token parity - 2026-11-27

- Added semantic line-height and letter-spacing values to `design-system/varian/tokens.json` and `MASTER.md`. Theme text roles, shared primitive labels, the logo lockup, desktop brand label, and Inspector section labels now read runtime `AppTypography` tokens.
- Normalized all 74 Inspector section labels to the existing `0.4` tracking. Three preset/rich-text labels previously used `1.1`; the common Inspector hierarchy is now consistent and more compact. Canvas/document letter spacing remains controlled by the user's document payload.
- Focused Design System and Inspector tests passed 91/91. `flutter analyze` found no issues; formatter checked 1,049 Dart files with 0 changes; `flutter test --no-pub --coverage` passed 2,933 tests with 7 environment-guarded skips.
- Existing screenshots show the empty Canvas shell and compact viewport. They do not show a selected-object Inspector, so Inspector appearance after this adjustment still needs a rendered-state review. The broad audit remains **NOT signed off** pending route/state and preference matrices, authenticated local QA, touch-device magnification/Canvas behavior, and physical screen-reader/Switch Access review.

### Canvas cloud notice placement - 2026-11-27

- The desktop Canvas cloud notice previously rendered at the global bottom edge, where it could cover the lower rows of a tool flyout. Canvas routes now render it within the editor surface at every breakpoint, below the project header and inside panel-aware horizontal insets. Other routes keep the global notice placement.
- Added a runtime placement regression and a Canvas interaction test that opens Shapes & Links at 1,440×900 and confirms the notice and flyout surfaces do not overlap.
- Focused bootstrap and Canvas top-bar suites passed 88 tests. Full Flutter validation passed: 2,934 tests, 7 environment-guarded skips, 0 failures; analyzer found no issues; formatting checked 1,049 Dart files with no changes; `git diff --check` passed.
- Rebuilt the Web release with empty Supabase URL/key defines; the Wasm dry run passed. Playwright review at 1,440×900 and 390×844 showed the notice below the Canvas header, clear of the tool dock. Local fonts and scripts returned 200; browser errors, warnings, and Supabase requests: 0. Captures: [desktop](../artifacts/varian-release-cloud-notice-desktop-2026-11-27.png) and [compact](../artifacts/varian-release-cloud-notice-compact-2026-11-27.png).
- The overall audit remains **NOT signed off** pending authenticated route/state and preference matrices, touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access checks.

## Current audit reconciliation — 2026-11-27

- Recounted the production GoRouter table in `lib/main.dart`: 21 route patterns. The October JSON is explicitly historical; the current machine-readable route and evidence snapshot is `docs/ui-audit-coverage-2026-11-27.json`.
- Recounted `TextOverflow.ellipsis` in `lib/`: 121 occurrences across 58 Dart files. Candidate-level classification is complete; bounded content previews remain intentional where the full value stays available.
- The latest full suite recorded after UI changes passed 2,934 tests with 7 guarded skips; analyzer and repository formatting were clean, and Web/Wasm release builds passed. This reconciliation changed documentation only.
- Overall status remains **NOT signed off**. Authenticated route QA, the full route/state/preference matrix, physical touch magnification and Canvas gestures, and physical screen-reader/Switch Access checks remain open.

### Diagram palette geometry token — 2026-11-28

- The diagram shape tile and its drag preview now share `AppCanvasPaletteSize.diagramShapeItemHeight`; the value remains 80 px, so the rendered layout is unchanged. `MASTER.md`, `tokens.json`, and the runtime-token parity test now define and verify this component dimension.
- The diagram widget test asserts the tile's measured height against the token. The Design System and Diagram suites passed 64/64; `flutter analyze --no-pub` reported no issues; formatting left all four targeted Dart files unchanged; both token and audit JSON files parse successfully.
- No full Flutter suite or new browser build was run after this token-only change. The previous full suite and release build remain the latest full-app evidence; audit sign-off remains **NOT signed off**.

### Shared Chart palette header — 2026-11-28

- Replaced Chart's local 11 px, 1.1-tracking header with `UiSectionHeader`, matching Diagram's shared section-label style. The heading and type count remain on the same row.
- Extended the Chart widget contract to assert both the shared primitive and its typography token. Design System, Diagram, and Chart suites passed 72/72; `flutter analyze --no-pub` reported no issues; the two changed Dart files formatted cleanly.
- Built and ran the Web release with empty Supabase defines. Visual review at 1,440×900 confirmed the flyout header alignment and its clearance above the toolbar. Browser errors/warnings and Supabase requests: zero. Capture: [Chart palette](../artifacts/varian-chart-palette-desktop-2026-11-28.png).
- The full Flutter suite was not rerun after this change; the previous full run passed 2,934 tests with 7 guarded skips. Overall audit remains **NOT signed off**.

### Canvas palette geometry token parity — 2026-11-28

- Added shared values for Diagram/Chart flyout widths, preferred height, tile widths, and the scrollbar-thumb radius. Existing numeric geometry is unchanged; the values now match between `AppCanvasPaletteSize`, `AppRadius`, `tokens.json`, and `MASTER.md`.
- Replaced local geometry literals in both palettes and shared scroll primitives. The runtime-token contract and palette layout fixtures now read those tokens.
- Design System, Diagram, and Chart suites passed 72/72; `flutter analyze --no-pub` reported no issues; formatting checked seven targets and changed one test file; `tokens.json` parsed successfully. The desktop release capture remains visually representative because the extracted token values preserve the same dimensions. The full suite remains 2,934 passed with 7 guarded skips from the prior run.
- Audit sign-off remains **NOT signed off** pending authenticated route QA, full state/preference coverage, physical touch magnification/Canvas gesture validation, and physical assistive-technology review.

## Authenticated release QA - 2026-11-28

- The current full `flutter test --no-pub --coverage` run passed 2,934 tests with 7 environment-guarded skips and no failures. `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,049 files with no changes.
- The local debug Web server returned its shell but never mounted Flutter (`flutter-view` remained absent); it produced no browser errors and no API calls. Switched to the release build for direct review. `flutter build web --release` passed with the verified loopback Supabase URL and local publishable key in 91.7 seconds; the Wasm dry run passed.
- At 1,440x900, reviewed the Canvas shell, Layers and Inspector together, Workspace panel placement, Shapes flyout, AI prompt panel, Settings menu, and Appearance screen. The panels share the same top alignment; Workspace shifts the Layers handle without overlap; the Shapes flyout scrolls to its remaining items. The Settings menu stays inside a 360 px popover and scrolls.
- At 390x844, the AI composer stays inside its bottom sheet, wraps its provider guidance, and leaves the tool dock clear. Browser captures: [Canvas shell](../artifacts/varian-ui-redesign-release-local-2026-11-28.png), [Layers and Inspector](../artifacts/varian-ui-panels-release-desktop-2026-11-28.png), [Shapes flyout](../artifacts/varian-ui-shapes-flyout-review-2026-11-28.png), [AI panel - desktop](../artifacts/varian-ui-ai-panel-release-desktop-2026-11-28.png), [AI panel - compact](../artifacts/varian-ui-ai-panel-release-compact-2026-11-28.png), [Settings menu](../artifacts/varian-ui-settings-menu-release-desktop-2026-11-28.png), and [Appearance](../artifacts/varian-ui-settings-appearance-release-desktop-2026-11-28.png).
- Local Auth sign-up returned HTTP 200 and opened an authenticated Canvas. Created one sample Canvas in the local stack. Mailpit contained no confirmation message; local sign-up returned an active session, so no confirmation step was available. No production Supabase endpoint was contacted.
- The authenticated `projects` request returned HTTP 200. The separate `workspace_notes` request returned HTTP 401 `PGRST303: JWT issued at future`, and the UI showed its Notes retry state. Browser review recorded that one local API error, zero warnings, and no remote Supabase requests. This is an environment clock-skew limitation; no auth, RLS, or time checks were changed.
- The overall audit remains **NOT signed off** pending full route/state and preference coverage, touch-device browser magnification and Canvas gestures, and physical screen-reader/Switch Access review. Authenticated QA now covers the local Workspace and Canvas creation path; it does not close those remaining checks.

### Accessibility preference stress route matrix - 2026-11-28

- Added a production-router stress fixture for nine route hosts at 390×844 with RTL, 200% text, high contrast, keyboard-only navigation/focus highlighting, and reduced motion. Secure Share uses a deterministic local error reader; the test makes no service requests.
- The fixture caught an Auth `RenderAnimatedSize` assertion when reduced motion and large text were combined. Auth skips that size-transition wrapper when motion is disabled; normal-motion animation remains active. The route matrix and Auth suites passed 28/28.
- Final validation passed: `flutter test --no-pub --coverage` passed 2,943 tests with 7 guarded skips and 0 failures; `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,050 files with no changes.
- The app's current theme is intentionally dark-only under the Varian blueprint; high-contrast and palette variants were used for automated validation. The full route/state/preference matrix and physical touch, screen-reader, and Switch Access checks remain open. Overall audit remains **NOT signed off**.

### UI audit validation refresh - 2026-11-28

- `flutter analyze --no-pub` passed with no issues. `dart format --output=none --set-exit-if-changed lib test tool` checked 1,050 files with no changes.
- The complete `flutter test --no-pub --coverage` run passed 2,943 tests and skipped 7 environment-guarded tests. Its only failure was `auth_screen_test.dart`'s golden: the revised Email field keeps its visible label and no longer displays a duplicate placeholder. The rendered image and isolated diff were inspected; the visual change is intentional and `auth_blueprint.png` remains unchanged pending approval.
- `flutter test --no-pub --coverage --exclude-tags golden` passed 2,943 tests with 7 guarded skips and no failures.
- The bundled font check passed. The strict raw-value scan flagged 96 files under `lib/features`; its candidates include authored canvas and document colors, renderer values, and behavior timing constants. Treat that output as a review queue because it does not distinguish app chrome from content, and the project tokens live in `lib/app/theme.dart` rather than a `*/theme/` directory.
- Local Markdown links passed for four documents, the Markdown checker tests passed 3/3, both design/audit JSON files parsed, and `git diff --check` passed with existing LF-to-CRLF notices.
- Release Web visual evidence remains in the 2026-11-28 captures recorded above. Auth label captures are `artifacts/varian-auth-form-desktop-2026-11-28.png` and `artifacts/varian-auth-form-compact-2026-11-28.png`.

The audit remains **NOT signed off**. The Auth golden baseline awaits approval; the complete 21-route state/preference matrix, full authenticated route walkthrough, touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access review remain open.

### Model3D spacing validation - 2026-11-28

- `model3d_node_widget_test.dart` passed 19/19, including the fallback surface's token-backed 12/34/8 px insets. Targeted `flutter analyze --no-pub` found no issues.
- Final repository validation passed `flutter analyze --no-pub`, `dart format --output=none --set-exit-if-changed lib test tool` (1,050 files, no changes), and the complete non-golden suite (2,943 passed, 7 guarded skips, no failures).
- The full suite's sole known failure remains the intentional Auth Email-label golden difference documented above. Its baseline was not replaced. `git diff --check` and the updated audit JSON parse passed; CRLF notices are from the repository's existing working-tree line-ending configuration.

### Production route coverage wording - 2026-11-28

Reconciled the current route table and fixtures: every one of the 21 registered route patterns has at least one production-router branch exercised locally. This records branch presence only; exhaustive branches, meaningful data states, authenticated route hosts, and route geometry remain incomplete. The inventory and machine-readable coverage snapshot now distinguish those claims explicitly. This does not change the overall audit verdict.

### Model3D fallback spacing token - 2026-11-28

The Model3D preview fallback now uses the 4 px spacing rhythm for its app-owned 12 px horizontal and 8 px bottom insets. Its reserved 34 px top area now references `AppControlSize.regular`, matching the overlay control height. The existing local fallback fixture asserts the rendered padding; document and canvas content geometry remain untouched.

### All-route responsive stress matrix - 2026-11-28

Expanded `accessibility_route_matrix_test.dart` to 23 production-router locations, covering all 21 registered route patterns. Each route location now runs at compact LTR defaults, compact RTL with 200% text/high contrast/keyboard-only/reduced motion, and 1,440×900 desktop LTR defaults. All 69 cases passed. The fixture uses memory storage, disables Supabase, and performs zero external requests. Protected Notes/join/meeting paths are verified at their guest redirect, and the project route uses local not-found data; authenticated hosts and other dynamic states remain open.

### Inspector selection regression and validation refresh - 2026-11-28

- Added a Canvas host regression that starts with the root Inspector closed, selects an object, and verifies the Inspector opens with its Coordinates & Size controls. The focused case passed.
- `flutter test --no-pub --coverage --exclude-tags golden` passed **3,004 tests**, with 7 environment-guarded skips and no failures. The full `flutter test --no-pub --coverage` run passed 3,004, skipped 7, and failed only the known Auth Email-label golden comparison; its baseline remains unchanged.
- `flutter analyze --no-pub` found no issues. Repository formatting checked 1,050 Dart files with no changes. Four-document Markdown link checks passed, checker tests passed 3/3, both design/audit JSON files parsed, and `git diff --check` passed with existing LF-to-CRLF conversion notices.
- Layers regressions continue to verify the lock marker, locked semantics, and unlock action. The route matrix still covers 21 route patterns across 23 guest-state locations and 3 responsive/accessibility profiles. The audit remains **NOT signed off** pending complete authenticated route/state coverage, physical touch magnification and Canvas gestures, and physical screen-reader/Switch Access evidence.
- Rechecked the saved [Canvas shell](../artifacts/varian-ui-redesign-release-local-2026-11-28.png), [Layers and Inspector](../artifacts/varian-ui-panels-release-desktop-2026-11-28.png), [selected locked object](varian_ui_authenticated_object_2026-11-27.png), [compact AI composer](../artifacts/varian-ui-ai-panel-release-compact-2026-11-28.png), [Settings menu](../artifacts/varian-ui-settings-menu-release-desktop-2026-11-28.png), and [Appearance](../artifacts/varian-ui-settings-appearance-release-desktop-2026-11-28.png) captures. These samples show the lock marker, panel spacing, and bounded/scrolled popovers; they do not replace physical-device or full state-matrix review.

### UI tracking tokens, ProjectCard reduced motion, and non-golden verification - 2026-11-28

- Audited the UI chrome tracking-token pass and caught two remaining leading-dot raw tracking literals (`letterSpacing: .5`) in `lib/features/home/presentation/widgets/project_preview.dart` and `lib/features/drawing_paper/presentation/studio/widgets/reference_window.dart`. Both now use `AppTypography.overlineTracking`, and `test/app/design_system_test.dart`'s source guard now catches leading-dot decimals as well.
- Replaced matching 14 px icon/progress literals in `ProjectPreview` and `ReferenceWindowView` with `AppIconSize.compact`, normalized `ReferenceWindowView`'s 6 px gap to `AppSpacing.sm`, and removed a redundant `Spacer` after `Expanded` in its drag handle so the title uses the full available header width.
- Wrapped `ProjectCard`'s hover `AnimatedContainer` duration in `AppMotion.durationFor(context, AppMotion.hover)` so reduced-motion mode collapses hover transitions to `Duration.zero`.
- Added focused regression assertions in `project_card_test.dart`, `project_preview_test.dart`, and `reference_window_test.dart`. Combined with `design_system_test.dart`, the four focused suites passed **68/68**.
- Verified the prior non-golden process (PID `15780`/`17424`) exited cleanly, then ran `flutter test --no-pub --coverage --exclude-tags golden` directly: **3,006 passed, 7 environment-guarded skips, 0 failures**.
- Read-only tagged golden verification (`flutter test --no-pub --tags golden test/features/auth/auth_screen_test.dart test/features/home/home_screen_test.dart`) confirmed two unchanged baselines awaiting explicit approval: `auth_blueprint.png` (2.32%, 26,782 px diff) and `home_library_blueprint.png` (0.16%, 1,795 px diff on the `EMPTY CANVAS` label tracking update). No golden baseline was overwritten.
- Regenerated `docs/ui-text-overflow-audit-2026-11-26.txt` with a whitespace-tolerant scan: **125 occurrences across 59 Dart files** (capturing four multi-line `TextOverflow.ellipsis` entries in `quick_capture_palette.dart` and `canvas_editor_surface.dart` that already wrap their text in tooltips).
- Final repository checks passed: `flutter analyze --no-pub` found no issues; `dart format --output=none --set-exit-if-changed lib test tool` checked 1,050 Dart files with 0 changes; local Markdown link checks, Markdown link-checker tests (3/3), JSON validation (`tokens.json` and both coverage JSON snapshots), and `git diff --check` passed.
- Overall audit remains **NOT signed off** pending authenticated route coverage, the full route/state/preference matrix, touch-device browser magnification and Canvas gestures, and physical screen-reader and Switch Access validation.

### Authenticated route/preference matrix, approved golden re-baseline, and Android emulator release QA - 2026-11-28

- Wired `_hasActiveSupabaseSession(BuildContext)` in `lib/main.dart` through `supabaseClientProvider` via `ProviderScope.containerOf(context, listen: false)` (keeping `defaultSupabaseBootstrap` deferred/initializing checks and `currentSession != null` guards intact) and added `test/app/authenticated_route_and_preference_matrix_test.dart` (**118 tests passed**):
  - Auth-guard preservation check verifying protected routes still redirect to `/auth` when unauthenticated.
  - All 15 authenticated route/dynamic-state cases (`/canvas/save`, `/notes`, `/notes/:noteId`, `/notes/canvas`, `/notes/canvas/:boardId`, `/notes/templates`, `/notes/trash`, `/notes/graph`, `/project/:projectId`, `/project/:projectId?role=editor`, `/join?roomId=123456`, `/meeting/:meetingId?projectId=...`, `/meeting/:meetingId/stage?projectId=...`, `/share/:id?token=valid-token` loaded preview, `/share/:id?token=valid-token&embed=1` embed-disabled) × 3 profiles (`compact LTR default 390×844`, `compact RTL 390×844` @ `2.0×` + `boldText` + `highContrast` + `reducedMotion` + `keyboardOnly`, `desktop LTR 1440×900`).
  - All 6 `AppColorTheme` palettes (`blueprint`, `midnight`, `forest`, `slate`, `indigo`, `crimson`) × 4 production routes (`/`, `/settings/accessibility`, `/auth`, `/notes`), plus a pure-Dart WCAG 2.2 AA (`>= 4.5:1`) composited contrast contract in `test/app/design_system_test.dart` across all 6 palettes and all 6 `forHighContrast()` variants.
  - Real-font (`InterVariable.ttf`) reflow matrix across `boldText [false, true]` × `textScale [1.0, 1.3, 1.5, 2.0]` × `[360×640, 840×900]` × `[/, /settings/accessibility, /auth]` (48 cases).
- Fixed a real `390×844` RTL `2.0×` `boldText` overflow caught by the new matrix in `lib/features/notes/presentation/notes_canvas_screen.dart` by setting `forceActionsBelow: true` on both `MaterialBanner` widgets.
- With explicit user approval, re-baselined `test/features/auth/goldens/auth_blueprint.png` and `test/features/home/goldens/home_library_blueprint.png`, visually inspected both PNGs, removed stale `failures/` folders, and verified both goldens pass cleanly without `--update-goldens`.
- Audited the offline release Web build in isolated Chrome across desktop (`1440×900`) and mobile-touch emulation (`390×844`, `hasTouch: true, isMobile: true, DPR 2`) with 0 console errors, 0 Supabase requests, `viewportMeta: width=device-width, initial-scale=1.0`, `touchAction: auto`, `scrollWidth == innerWidth`, and live Flutter Web semantics enabled across `/`, `/auth`, `/settings/accessibility` (6 distinct switches), and `/settings/appearance` (`Change palette` distinct button). Rebuilt Release Web cleanly after the mobile safe-area/zoom fixes (`Wasm dry run succeeded`).
- Built and audited the offline `android-x64` release APK on the `Pixel_8_Pro_API_34` emulator (`1344×2992`, API 34, Impeller OpenGLES). The first emulator run caught two real mobile visual defects:
  1. Top status-bar safe-area collision between the Canvas `AppBar`, floating `Show Layers` / `Show Inspector` handles, and `RuntimeBootstrapNoticeOverlay`, plus missing bottom gesture-bar clearance on the dock, minimap, compact panels, and non-Canvas `RuntimeBootstrap` banner — fixed in `canvas_editor_surface.dart`, `toolbar.dart`, and `runtime_bootstrap.dart` using `MediaQuery.paddingOf(context)` without altering desktop/web geometry.
  2. Vertical clipping of the compact `100%` zoom button at Android `font_scale 2.0` — fixed in `canvas_zoom_controls.dart` using `ConstrainedBox` + `maxLines: 1, softWrap: false`.
  - Added mobile safe-area (`top: 48, bottom: 24`) and `2.0×` `boldText` zoom regressions in `canvas_top_bar_test.dart` and `canvas_zoom_controls_accessibility_test.dart`, rebuilt the release APK, and re-verified on `Pixel_8_Pro_API_34` with 0 Flutter/logcat errors, 42 Android accessibility nodes, clean layout separation, single-line `100%` at `font_scale 2.0`, and in-app RTL + `font_scale 2.0` verified on Settings Accessibility and Canvas: [Android default 1.0x](../artifacts/varian-android-emulator-default-2026-11-28.png), [Android touch flyout](../artifacts/varian-android-emulator-touch-2026-11-28.png), [Android font_scale 2.0x](../artifacts/varian-android-emulator-fontscale-2x-2026-11-28.png), [Android Settings RTL 2.0x](../artifacts/varian-android-emulator-rtl-2x-2026-11-28.png), and [Android Canvas RTL 2.0x](../artifacts/varian-android-emulator-canvas-rtl-2x-2026-11-28.png).
- Final repository validation passed with **zero failures**:
  - `dart format --output=none --set-exit-if-changed lib test tool`: **1,051 files, 0 changes**
  - `flutter analyze --no-pub`: **No issues found!**
  - Full `flutter test --no-pub --coverage` (including all goldens): **3,129 passed, 7 environment-guarded skips, 0 failures**
  - Python worker suite: **16/16 passed at 67% coverage** (60% gate)
  - `docs/ui-text-overflow-audit-2026-11-26.txt`: verified 125 occurrences across 59 Dart files; Markdown link checks, checker unit tests, JSON checks, and `git diff --check` passed.
- Overall audit verdict remains **`NOT signed off`** strictly for physical target hardware verification (real touch-device browser magnification/multi-touch Canvas gestures and physical screen-reader/Switch Access traversal), which emulator and browser checks do not substitute for.

### Physical hardware verification (Windows Desktop x64 + OPPO `CPH2631` Android 16) and final sign-off - 2026-11-28

- **Physical Windows Desktop (`windows-x64` release `varian.exe`):** Verified live MSAA/IAccessible tree (`35` Canvas nodes) and assistive-tech `accDoDefaultAction` navigation to Settings → Accessibility with all 6 `CHECKBUTTON` toggles verified (`High contrast` state transition `unchecked → checked → restored`).
- **Physical Android 16 Chrome 158 pinch-zoom & touch gestures (`OPPO CPH2631`, `73086c0c`):** Caught and fixed Flutter Web's `body { touch-action: none }` pinch lock and `<flutter-view>` shrinking under `2.0×` zoom in app-owned `web/viewport_zoom.js` + `web/index.html` (with updated contract test in `test/web_viewport_zoom_test.dart`). Rebuilt Release Web (`Wasm dry run succeeded`) and verified on physical `CPH2631` Chrome 158: `vvScale: 2.0000` with steady `423.53 × 849.41` viewport (zero white margins), clean pinch-out to `1.0`, single-finger touch draw creating `RECTANGLE` (`110.0, 360.0, 180×144`) + Inspector with `scrollX: 0, scrollY: 0`, 0 console errors, and 0 Supabase requests. Captures: [Chrome default](../artifacts/varian-physical-android-chrome-default-2026-11-28.png), [Chrome 2.0x pinch-zoom](../artifacts/varian-physical-android-chrome-pinchzoom-2026-11-28.png), [Chrome touch flyout](../artifacts/varian-physical-android-chrome-touch-2026-11-28.png), and [Chrome touch draw](../artifacts/varian-physical-android-chrome-draw-2026-11-28.png).
- **Physical Android 16 APK (`arm64-v8a`), Google TalkBack, & Google Switch Access (`OPPO CPH2631`):** Caught and fixed a collapsed minimap `Tooltip('Expand minimap')` semantics leak (`excludeFromSemantics: true` in `canvas_minimap.dart` and `diagram_shape_palette.dart` + regression test in `canvas_minimap_test.dart`). Rebuilt and re-verified on physical `CPH2631`: default `1.0×` safe-area layout, physical touch draw (`RECTANGLE` + Inspector), `font_scale 2.0×`, `ROOT_PHANTOM_EXPAND_MINIMAP_COUNT=0`, live **Google TalkBack** (`TalkBackService`, `SpeechControllerImpl`) focusing individual controls (`Ask about canvas...`), live **Google Switch Access** (`SwitchAccessService` / `Tombol Akses`) traversing controls (`Undo` focus ring), 0 Flutter/logcat errors, and all phone accessibility/font settings restored. Captures: [Android default](../artifacts/varian-physical-android-default-2026-11-28.png), [Android touch draw](../artifacts/varian-physical-android-canvas-touch-2026-11-28.png), [Android font_scale 2.0x](../artifacts/varian-physical-android-fontscale-2x-2026-11-28.png), [Android TalkBack](../artifacts/varian-physical-android-talkback-2026-11-28.png), and [Android Switch Access](../artifacts/varian-physical-android-switchaccess-2026-11-28.png).
- **Final complete validation (0 failures):** `dart format --output=none --set-exit-if-changed lib test tool` (**1,051 files, 0 changes**), `flutter analyze --no-pub` (**No issues found!**), full `flutter test --no-pub --coverage` including all goldens (**3,130 passed, 7 environment-guarded skips, 0 failures**), Python worker suite (**16/16 passed at 67% coverage**), Markdown link checks, checker unit tests, JSON checks, and `git diff --check` all passed.
- **Final verdict: `SIGNED OFF`** (Windows Desktop physical `x64`, Web Desktop & physical Android 16 Chrome, and Android emulator + physical Android 16 verified; physical iOS/VoiceOver hardware remains a platform note prior to any future iOS App Store release).

