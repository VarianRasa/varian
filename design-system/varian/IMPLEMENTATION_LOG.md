# Varian UI redesign implementation log

**Started:** 2026-11-26  
**Authority:** [`MASTER.md`](MASTER.md), [`tokens.json`](tokens.json), `lib/app/theme.dart`, and the repository `AGENTS.md`  
**Status:** The cross-feature design-system pass and automated verification are in place. Full route/theme/direction/text-scale/reduced-motion review and target-device accessibility sign-off remain open. Live authenticated QA is blocked by the unavailable local Docker daemon; no production backend was contacted. Mobile Lighthouse still flags disabled browser zoom in the pinned Flutter 3.44.8 full-page web embedder. The latest analyzer run is clean.

## Baseline before this redesign pass

| Check | Result |
|---|---|
| `flutter analyze --no-pub` | 34 findings: 2 errors, 1 warning, and 31 infos. The errors were a version-vector type promotion in `notes_canvas_document.dart` and a stale `onAiPressed` parameter in a canvas toolbar test. |
| `flutter test --no-pub --coverage` | 2,707 passed, 45 failed, 7 skipped. The initial run took about seven minutes; its complete failure list was not retained. |

The baseline findings predate the redesign changes in this log. The local worktree already contained broad changes across application, platform, feature, and test files; those changes are being preserved.

## Initial codebase audit

- The app has roughly 174 UI Dart files across about 30 feature areas, including the canvas editor, workspace/home, auth, settings, AI, diagrams, charts, drawing studio, collaboration, documents, media, and presentation.
- A broad first-pass scan found about 717 `Color(0x...)` literals, 266 `Colors.*` references, 437 numeric `fontSize` values, 153 inline `Duration` values, 59 numeric corner radii, and 550 numeric width/height values under `lib/`. These counts include document/canvas rendering and layout data, so they need classification before migration; document payload colors and canvas painter colors must remain user content rather than app chrome tokens.
- Shared styling is concentrated in `lib/app/theme.dart` and `lib/app/widgets/ui_primitives.dart`. The primitives already cover buttons, icon actions, fields, dialogs, surfaces, menus, badges, tabs, and loading/empty states, but the same file also includes old editorial/Benji-named helpers whose visual language needs a usage audit against Varian's compact blueprint direction.
- Existing semantic color and geometry values are close to the Varian blueprint, but the theme composition still generated Material colors with `ColorScheme.fromSeed`, and token reads silently fell back to generic light/dark palettes when the extension was missing.
- Inter is bundled as `assets/fonts/InterVariable.ttf` with `assets/fonts/Inter-OFL.txt` and registered in `pubspec.yaml`. The `google_fonts` dependency remains in use for selectable, user-authored document fonts; that content-font path is separate from app chrome.
- The route and feature inventory is broad enough that a one-screen redesign is insufficient. Migration is planned in shared foundations first, then canvas/workspace, then the remaining feature groups.

## Completed in this pass

- Replaced `ColorScheme.fromSeed` with an explicit scheme sourced from `AppTokens`, including surface containers, outlines, inverse roles, scrim, and status roles.
- Added asserting `AppTokens.of(context)` access and removed silent generic-theme fallbacks from `BuildContext.appTokens` and `ThemeData.appTokens`.
- Fixed the notes version-vector validation error by promoting validated key/value locals.
- Removed the obsolete standalone `CanvasToolbar.onAiPressed` test. The AI prompt toggle belongs to the canvas editor header and is already covered by the canvas-level visibility test.
- Aligned compact-scale assertions in `design_system_test.dart` with the documented token values in `MASTER.md` and `tokens.json`.
- Constrained the floating AI composer to the available viewport height and the shared popover maximum, with internal scrolling for narrow or short layouts. Added focused canvas coverage for the prompt, attachment, and send controls staying inside the composer.
- Replaced ad hoc authentication transitions with `AppMotion` durations and curves while respecting reduced motion. Raised the auth template showcase labels to the documented minimum text scale and aligned its icons, plus the home quick-start/project-card radii and icons, to shared geometry tokens.
- Routed AI conversation auto-scroll through `AppMotion` so its duration, curve, and reduced-motion behavior match the rest of the editor.
- Replaced chart axis, radar, tooltip, pie value, touch-label, and legend sizes at 8–10 px with the shared `labelSmall` metadata style (11.5 px) and `labelMedium` title style (12 px). The native canvas fallback now uses the same typography values and the shared panel radius token.
- Added a chart regression assertion for line-axis, legend, and radar typography. The chart widget and canvas painter suites pass without layout or rendering errors.
- Tightened the chart picker tiles from 64 px to 56 px, switched the tile icon to the 20 px token, and removed the editor header's local 11 px override so it inherits the shared metadata style. A first 52 px trial overflowed by 1 px; the tested 56 px size retains compactness without clipping.

## Work plan and review gates

1. Reconcile the baseline and token implementation. Keep application chrome styling separate from user-authored canvas/document data.
2. Harden shared primitives and component themes: focus, disabled, selected, error, empty/loading, keyboard, text scaling, semantics, compact sizing, and reduced motion.
3. Redesign the canvas editor and its panels as the primary work surface while preserving tools, layer/inspector behavior, selection, shortcuts, collaboration, and persistence.
4. Migrate home/workspace, auth, settings, and dialogs to the same layout, typography, spacing, surface, and action patterns.
5. Audit and migrate remaining feature screens (AI, diagrams/charts, drawing, documents, media, collaboration, presentation, import/export, and governance), preserving user data styling and feature behavior.
6. Run analyzer, focused and full tests, local app QA, and the final accessibility/visual review. Record findings, fixes, and limitations here.

The final visual review remains pending until the implementation is complete and automated checks are green. Local interactive QA must use the repository's loopback Supabase workflow and disposable local accounts only.

## Additional compact-token pass (2026-11-26)

- Added `AppTypography.bodySize` at 13.5 px and connected the existing `font.size.body` value from `tokens.json` to `ThemeData`. The design-system test now asserts the shared constant rather than repeating a literal.
- Replaced 147 inspector text sizes and eight label sizes with shared typography tokens. Inspector source badges use panel, border, and muted-text tokens. The remaining inspector hits are document defaults and a notification timeout.
- Aligned collaboration comment metadata to 11.5 px, names to the 12 px label token, and message text to the themed 13.5 px body style.
- Aligned canvas header collaboration statuses to semantic Blueprint status tokens; compact status labels, breadcrumbs, media captions, and history metadata now use the shared text scale. Canvas object palettes and rendering data remain content values.
- Migrated typography and shape values in component, column-card, to-do, table, annotation-pin, and sketch-card editors. To-do priority and metadata badges now meet the documented 11.5 px metadata size. Shared primitives use theme-derived hover, shadow, overlay, and toast-contrast colors.
- Added a to-do editor widget check for readable priority and assignee metadata at a compact viewport.
- The design-system raw-value script decreased from 1,488 matches to 1,216 across 147 files in this continuation. Its largest remaining groups are theme token definitions and canvas/document rendering or payload values. The font bundling check still flags `google_fonts` in `node_painter.dart`, which provides selectable user-authored document fonts; this content-font path is not part of interface typography.
- Follow-up pass centralized the ease-in curve and stagger timing, aligned comment-thread/metadata typography, and tokenized toolbar, PDF badge, and drawing-studio control geometry. PDF annotation colors and drawing palettes remain user content.

## Continued cross-feature audit (2026-11-26)

- Model3D preview badges, header labels, fallback copy, and clipping radii now use the shared typography, spacing, and shape tokens. User-entered annotation text and document lighting remain content/rendering values.
- Search keyboard guidance and presentation device/slide metadata now use the shared monospace scale instead of local font sizes.
- Inline audio and link cards now use theme label/body styles for titles, URLs, descriptions, error text, and playback metadata. The compact audio duration row clips safely instead of crowding its mute action.
- Map previews now use theme surfaces and status color. The location label and OpenStreetMap attribution occupy separate top/bottom positions, use readable shared type styles, and no longer overlap.
- This pass preserves feature behavior and user-authored content styling while tightening the shared application chrome. Impeccable is not installed in this runtime; the review follows the established Varian blueprint and the available official Flutter design-system and design-review skills.

## Canvas and collaboration polish (2026-11-26)

- Replaced the layer pin-count emoji with the shared push-pin icon and metadata type. Screen readers now receive the annotation count as a label, and lock state remains independently announced.
- Minimap labels, comment notification metadata, collaboration conflict copy, inspect output, recovery metadata, and capture status now use semantic typography roles. The minimap's secondary label no longer drops below the documented metadata size.
- The changes affect presentation only; lock/unlock, selection, viewport movement, conflict resolution, export/copy, and recovery actions retain their existing callbacks.

## Validation log

| Date | Check | Result |
|---|---|---|
| 2026-11-26 | Baseline analyzer and full test suite | See the baseline table above. |
| 2026-11-26 | Analyzer after foundation pass | 0 errors and 0 warnings; 29 info-level findings remain in Notes. Analyzer exits nonzero because of info findings. |
| 2026-11-26 | Dart formatting | Passed: 1,038 files checked, 0 changed. |
| 2026-11-26 | Flutter full test suite | Passed: 2,807 tests, 7 skipped, 0 failed. |
| 2026-11-26 | Focused auth/home UI regression tests after polish | Passed: 27 tests across auth, project cards, and home library widgets. |
| 2026-11-26 | Focused AI composer tests after motion update | Passed: 19 tests, including the compact composer bounds case. |
| 2026-11-26 | Worker API tests and coverage | Passed: 16 tests; 67% total coverage against a 60% gate using the locked dependencies and Python 3.12. |
| 2026-11-26 | Markdown link check and unit tests | Passed: `AGENTS.md` links valid; 3 checker tests passed. |
| 2026-11-26 | Chart typography pass | Passed: 11 chart widget and canvas painter tests; focused analyzer reported no issues. |
| 2026-11-26 | Final continuation format check | Passed: 1,039 Dart files checked, 0 changed. |
| 2026-11-26 | Final continuation analyzer | 0 errors, 0 warnings, 29 info-level findings in Notes; command exits nonzero because infos remain. |
| 2026-11-26 | Final continuation Flutter suite | Passed: 2,814 tests, 7 skipped, 0 failed. Live ACP, native media codec, and explicitly configured Supabase integration checks are guarded in this environment. |
| 2026-11-26 | Final chart regression suite | Passed: 28 chart creation, data editor, chart widget, and canvas painter tests after the 56 px picker update. |
| 2026-11-26 | Final release web build and visual smoke | Passed against loopback Supabase. Canvas rendered at 1,280×900 and 640×720 with no browser console errors or warnings; no account or canvas object was created. |
| 2026-11-26 | Local visual QA | AI composer inspected in the local canvas at 1,280×900 and 640×720. Composer controls remained visible with no overflow. Browser console had 0 errors and 1 Flutter viewport-meta replacement warning. |
| 2026-11-26 | Full Flutter regression suite after compact-token pass | Passed: 2,815 tests, 7 skipped, 0 failed. |
| 2026-11-26 | Collaboration, toolbar, PDF, drawing-studio, and design-system follow-up | Passed: 142 focused tests; analyzer reported no issues in the seven changed UI files. |
| 2026-11-26 | Model3D, media, links, search, and presentation follow-up | Passed: 174 focused tests, 4 skipped; analyzer reported no issues in the changed UI files. Map attribution now has a dedicated non-overlapping label. |
| 2026-11-26 | Canvas and collaboration polish | Passed: 175 focused tests across layers, minimap, collaboration, capture, inspect, and history; analyzer clean for the changed files. |
| 2026-11-26 | Full Flutter suite after cross-feature audit | Passed: 2,815 tests, 7 skipped, 0 failed. |
| 2026-11-26 | Full analyzer after cross-feature audit | 0 errors and 0 warnings; 29 info-level findings remain in Notes. Command exits nonzero because of info findings. |
| 2026-11-26 | Full format, local-link, and Markdown checks | Passed: 1,039 Dart files unchanged; `AGENTS.md` links valid and 3 checker tests passed. |
| 2026-11-26 | Local Chrome visual and semantics smoke | At 1,280Ã—900, Layers and Inspector align below the header with no top gap; Workspace and AI composer render. Browser console has 0 errors and 0 warnings. Semantics exposes panel names and actions. |
| 2026-11-26 | Final repository format check after follow-up | Passed: 1,039 Dart files checked, 0 changed. |
| 2026-11-26 | Remaining visual/accessibility audit | Pending: every screen and component state still needs light/dark, LTR/RTL, large text, reduced-motion, and target-device screen-reader/switch-access review. |
| 2026-11-26 | Compact-height AI composer regression | Passed in focused widget coverage at 390×480, 390×844, and 620×720; the short viewport retains a 16 px separation from zoom/minimap controls. |
| 2026-11-26 | Full Flutter regression suite after compact-height follow-up | Passed: 2,818 tests, 7 skipped, 0 failed. |
| 2026-11-26 | Settings release-build visual smoke | `/settings` rendered Overview and the Appearance, Accessibility, and Integrations navigation at 928×900; browser console had 0 errors and 0 warnings. Screen-reader semantics could not be reviewed from this build: Flutter exposed only its off-viewport “Enable accessibility” placeholder to the browser snapshot. |
| 2026-11-26 | Settings close-route regression | Passed: 9 Settings widget tests. Close now exits to the canvas from both Overview and a settings subsection. |
| 2026-11-26 | Accessibility runtime scope | Passed: 3 widget tests; app preferences and OS accessibility preferences reach MediaQuery, directionality, and focus highlighting. |
| 2026-11-26 | Shared primitive token follow-up | Passed: design-system and AI workflow review tests, 48 total; focused analyzer clean for both implementation files; Dart formatter reported 0 changes. |
| 2026-11-26 | Motion-token and Settings RTL follow-up | Replaced the last four app-level `Curves.easeInCubic` literals with `AppMotion.easeInCurve`. Passed: 37 auth, Capture, onboarding, and Settings regressions; 10 Settings tests including desktop RTL at 2× text; analyzer clean for the four implementation files and the Settings test. |
| 2026-11-26 | Varian UI golden follow-up | Replaced the generic color-strip smoke image with a blueprint workspace scaffold using shared tokens and real Inter font loading. All 5 visual goldens passed; analyzer clean for the golden test. |
| 2026-11-26 | Settings screen golden follow-up | Added a release-aligned Blueprint Overview snapshot with Inter; all 11 Settings tests and all 5 UI/canvas golden tests passed, and analyzer is clean for both changed test files. |
| 2026-11-26 | Full regression after golden and fixture updates | Passed: 2,826 Flutter tests, 7 skipped, 0 failed; the full run includes the refreshed Auth, Settings, workspace chrome, and canvas goldens. |
| 2026-11-26 | Full analyzer after golden and fixture updates | 0 errors and 0 warnings; 29 existing info-level findings remain in Notes. |
| 2026-11-26 | Canvas app-settings entry | Passed: the compact canvas action menu exposes the localized application Settings route. |
| 2026-11-26 | Focused analyzer and formatting after accessibility update | Passed: 5 accessibility/settings files and 2 canvas-menu files report no issues; formatting checks report 0 changed files. |
| 2026-11-26 | Full Flutter suite after accessibility, navigation, and shared-token follow-up | Passed with coverage: 2,823 tests, 7 skipped, 0 failed. |
| 2026-11-26 | Full analyzer after accessibility, navigation, and shared-token follow-up | 0 errors and 0 warnings; the same 29 info-level findings remain in Notes, so the command exits nonzero. |
| 2026-11-26 | Final repository checks after continuation | Passed: 1,040 Dart files checked with 0 formatting changes; `AGENTS.md` links valid and 3 checker tests passed; worker API 16 tests passed with 67% coverage against the 60% gate. |
| 2026-11-26 | Settings navigation semantics and target size | Passed: 12 Settings widget tests, including 44 px target checks, single actionable accessible names, RTL/large text, and refreshed Blueprint golden. Focused analyzer clean. |
| 2026-11-26 | Full Flutter suite after shared row update | Passed with coverage: 2,834 tests, 7 skipped, 0 failed. MediaKit printed its expected optional native dependency message in this environment. |
| 2026-11-26 | Full analyzer and Dart format after shared row update | Analyzer: 0 errors, 0 warnings, 29 existing info findings in Notes. Format check: 1,041 files, 0 changed. |
| 2026-11-26 | Worker and Markdown checks after UI update | Worker API: 16 tests passed, 67% coverage against a 60% gate using the project Python 3.12 environment. `AGENTS.md` links valid and 3 Markdown checker tests passed. |
| 2026-11-26 | Full Flutter suite after Notes action split | Passed with coverage: 2,835 tests, 7 skipped, 0 failed. |

### Final visual review gate

The latest browser check is a release-build smoke test, not a full design sign-off. A complete review still needs every reachable screen and meaningful state across light/dark, LTR/RTL, largest text scale, and reduced motion, plus a real target-class device pass with screen-reader and switch access. The design review workflow requires green analyzer/CI gates before that final sweep; `flutter analyze --no-pub` currently exits nonzero for 29 info-level findings in Notes, with 0 errors and 0 warnings. Keep the overall redesign in progress until the full matrix and device pass are completed.

The compact-height follow-up now covers three constrained viewport sizes, and the release settings smoke has no browser-console errors or warnings. The `/settings` semantics tree remains unavailable in the current Flutter release build, and the light/dark, RTL, largest-text, reduced-motion, screen-reader, and switch-access matrix remains pending.

The full Flutter suite also printed non-failing environment messages from Drift about multiple test database instances and from MediaKit about optional native runtime dependencies; all tests completed successfully.

## AI panel viewport regression follow-up (2026-11-26)

- Corrected the narrow desktop regression test to use a 1,000 px viewport. At 1,280 px, the Workspace panel and AI composer still fit beside the minimum canvas width, so expecting the Workspace panel to close there was incorrect.
- That 1,000 px test correction changed test coverage only: production layout still closes side panels when the available width cannot fit both panels and the minimum canvas area. A later compact-height follow-up also adjusts composer position for short viewports; see the validation entries above.
- Full Flutter suite after this follow-up: 2,816 passed, 7 skipped, 0 failed.
- Full analyzer: 0 errors, 0 warnings, and 29 pre-existing info-level findings in Notes.
- Dart formatting: 1,039 files checked, 0 changed.

## Compact-height composer and settings review (2026-11-26)

- Added `AppBreakpoints.compactViewportHeight` and adaptive vertical placement for the floating AI composer so it stays clear of canvas zoom and minimap controls on short windows.
- Added regression coverage at 390×480, 390×844, and 620×720. At 390×480, the composer keeps a 16 px gap above the zoom/minimap controls; the desktop Workspace, Layers, and Inspector arrangement remains intact.
- Rechecked the release build's Settings overview at 928×900. Its section navigation and overview card render without visible overflow; the browser console has no errors or warnings. This smoke check did not exercise the Appearance, Accessibility, or Integrations sections.
- Flutter's release semantics placeholder is positioned outside the viewport in the browser accessibility snapshot, so this pass could not validate the Settings controls with screen-reader semantics. The target-device assistive-technology pass remains open.

## Accessibility runtime and Settings navigation follow-up (2026-11-26)

- Extracted `AppAccessibilityScope` so persisted accessibility preferences are applied consistently at the app root while preserving stronger OS preferences: reduced motion, contrast, accessible navigation, text scale, and platform text direction.
- The scope applies forced RTL when requested and keeps focus highlighting visible for `alwaysShowFocus` or keyboard-only navigation. It restores the previous global focus-highlight strategy when removed, so widget tests and nested app lifetimes do not leak the override.
- Fixed the Settings `Close` action: it was disabled on Overview and returned subsections to Overview. It now consistently exits to the canvas route. Widget tests cover closing from both states.
- Added runtime widget coverage for combining app preferences with OS accessibility values. Focused tests passed: 3 runtime-scope cases and all 9 Settings screen cases. Analyzer and formatting passed for the five accessibility/settings files.
- Browser screen-reader validation remains pending; the release build exposes only Flutter's off-viewport accessibility placeholder to the browser snapshot.

## Application Settings entry and route follow-up (2026-11-26)

- Added the localized application Settings destination to the canvas Settings menu, so the `/settings` route is reachable from the editor instead of requiring a manually entered URL.
- Kept workspace and project settings actions in the existing menu. The application Settings entry uses the existing router route and its close action returns to the canvas.
- The top-bar menu regression, 3 accessibility runtime tests, 9 Settings widget tests, and final 2,823-test Flutter suite pass. Focused analysis is clean for the changed implementation/test files.

## Shared primitive token follow-up (2026-11-26)

- Replaced the compact header action viewport's literal 44 px height with `AppControlSize.minimumHitTarget`, keeping the configured accessibility target consistent with the actual control row.
- Replaced the theme palette description's local 11.5 px size and AI workflow artifact-reference's local 11 px size with `AppTypography.metadataSize`.
- Existing semantics, actions, spacing, and artifact display behavior are unchanged. Focused design-system and AI workflow tests passed (48 total), and analyzer is clean for both implementation files.

## Motion and Settings accessibility follow-up (2026-11-26)

- Replaced the remaining app-level `Curves.easeInCubic` values in auth, Capture, onboarding, and Settings with the shared `AppMotion.easeInCurve`. Their transition durations already use `AppMotion.durationFor`, so reduced-motion behavior remains immediate.
- Added a Settings widget case for desktop RTL with 2× text. The navigation rail mirrors to the right and remains visible without layout exceptions.
- Focused validation passed: 37 combined auth, Capture, onboarding, and Settings regression tests; all 10 Settings tests; analyzer clean for the four implementation files.

## Varian UI golden follow-up (2026-11-26)

- Replaced the unrelated three-color smoke fixture with the actual shared `UiPageScaffold`, tokenized header actions, surface, metadata, and workspace card in the default Blueprint palette.
- Loaded the bundled Inter font with Flutter's documented `FontLoader` flow. Without this, the test golden rendered Flutter's placeholder font blocks and could not verify product typography.
- Updated the smoke golden and reran the complete quality golden file: all 5 UI/canvas goldens pass; analyzer is clean for the test. This adds a reusable-chrome visual contract, not the full screen-by-screen review.
- Added a second snapshot of the actual Settings Overview under the default Blueprint palette. Its test harness now accepts a theme and disables the debug banner, matching the release app's presentation.
- Verified the rendered screenshot after loading Inter; the navigation rail, section hierarchy, and surface spacing are legible. All 11 Settings tests and both affected test-file analyzers pass.
- Added a shared golden-font loader for Inter and Flutter's Material Icons asset. Refreshed Auth and Settings goldens now show actual vector glyphs instead of placeholder squares.
- After updating both UI goldens and aligning the shared widget test app's debug banner with production, the full Flutter suite passed again: 2,826 tests, 7 skipped, 0 failed. Full analysis remains at 0 errors/warnings and 29 Notes infos.

## Home metadata and typography follow-up (2026-11-26)

- Home's `Saved locally` label and project modified date used the technical monospace helper. They are interface metadata, so both now use the Inter body-small role. The Blueprint Home golden now shows legible labels instead of fallback-font blocks, with a regression asserting the interface font.
- Changed `AppTypography.overline` to Inter. Blueprint documentation reserves monospace for IDs and technical values; the overline helper had contradicted that rule. Added a design-system assertion for the interface family and metadata size while keeping `AppTypography.mono` tabular for technical values.
- Full Flutter regression suite after the Home metadata/golden update: 2,827 passed, 7 skipped, 0 failed. The follow-up design-system suite passed all 47 tests; analyzer reported no issues in the five changed Dart files.
- Repository formatting check passed across 1,040 files with 0 changes. Full analyzer reported 0 errors, 0 warnings, and 29 info-level Notes findings; it exits nonzero for those findings.
- Full screen/state visual and accessibility matrix remains open. Light/dark, RTL, largest text, reduced motion, screen-reader, switch-access, and target-device review are still required before design sign-off.

## Human-facing metadata typography sweep (2026-11-26)

- Replaced general-purpose monospace styling on shared page eyebrows and badges with the Inter `overline` role. Status chips in the canvas, selected object type, presentation slide title, retry counts, recovery count, collaboration notification time, and Notes timestamps now use interface typography.
- Kept monospace for keyboard guidance, room codes, source paths, handoff output, device dimensions, zoom/rotation values, hex colors, and audio timecodes. These remain technical values.
- Refreshed the Home library and shared workspace chrome goldens to cover the corrected typography. The focused design-system, recovery, collaboration, Notes, Inspector, deletion, and presentation run passed 102 tests; Home and workspace golden runs also passed.
- Final Flutter regression suite after this sweep: 2,827 passed, 7 skipped, 0 failed. Full analysis found 0 errors and 0 warnings; the same 29 info-level findings remain in Notes. Analyzer is clean for all 13 changed UI/test files.
- Final Dart formatting check passed: 1,040 files, 0 changes. The full light/dark, RTL, largest-text, reduced-motion, screen-reader, switch-access, and target-device visual matrix remains open.

## Canvas accessibility and final regression follow-up (2026-11-26)

- Added accessible names and hints for the canvas gesture surface, live sync status, and compact/desktop zoom actions. The canvas gesture detector no longer contributes a second unnamed button; Layers remains the route for browsing individual objects.
- Set `UiMenuButton`'s `PopupMenuButton.tooltip` to its contextual action name. This removes the generic nested “Show menu” label while preserving keyboard activation and the visible tooltip.
- Reviewed the default Blueprint canvas and the open Layers/Inspector layout in local Chrome at 1,280×900. The panels align to the canvas edges and the canvas label appears after Flutter Web semantics are activated.
- Full Flutter suite before the final menu-label adjustment: 2,832 passed, 7 skipped, 0 failed. After the adjustment, the focused design-system, canvas top-bar, and Layers suites passed: 112 tests. Focused analyzer reported no issues in the six changed Dart files.
- Repository Dart format check passed across 1,041 files with 0 changes. Full analyzer reports 0 errors and 0 warnings; 29 pre-existing `info` findings remain in Notes and cause the command to exit nonzero.
- Lighthouse desktop snapshot reports Accessibility 94 and Best Practices 100. The earlier contextual-name mismatch is resolved. The remaining accessibility finding is Flutter Web's generated viewport meta tag (`maximum-scale=1.0, user-scalable=no`), which the Flutter engine enforces for pointer/touch handling; the editor still provides canvas zoom controls and app-level text scaling. The local development server also returns invalid/missing `robots.txt` and `llms.txt`, so those SEO/agentic findings do not represent the authenticated product routes.
- Final sign-off remains open for route-by-route light/dark, RTL, largest-text, reduced-motion, real screen-reader and switch-access, and target-device review. The viewport zoom limitation also needs a target-device assessment before claiming full web magnification support.

## Flyout accessibility and regression follow-up (2026-11-26)

- The Line tool was only 6.5 px tall in the semantics tree while partially clipped at the bottom of the scrollable flyout. The regression test now scrolls the Line item fully into view before asserting its accessible target; its semantics bounds then match the 44 px hit target.
- Updated Home and ProjectCard interaction tests to locate the project action menu by its rendered contextual tooltip. The menu continues to expose that tooltip as its accessible name; the test locator no longer depends on an inactive semantics tree.
- Focused validation passed: canvas top bar (60 tests), Home plus ProjectCard (25 tests), and the meeting lifecycle file (22 tests). Focused analysis passed for all four changed Dart/test files.
- Full Flutter suite after the locator correction: 2,832 passed, 7 skipped, 1 intermittent failure in `meeting_lifecycle_integration_test.dart`. The entire meeting lifecycle file passed when run alone (22 tests); the prior full run had 9 Home locator failures, which the correction resolved.
- Full analyzer reports 0 errors, 0 warnings, and 29 existing info findings in Notes; the command exits nonzero for those infos. Full formatter checked 1,041 Dart files with 0 changes. `AGENTS.md` local links and all 3 Markdown checker tests pass.
- Full route/state accessibility sign-off remains open: manual review still needs light/dark, RTL, largest text, reduced motion, screen-reader and switch-access on target devices, and browser magnification assessment.

## Canvas flyout web accessibility follow-up (2026-11-26)

- Live Flutter Web inspection found each tool name twice in the semantics DOM. Moved the visible label onto the merged button semantics and excluded the decorative icon/text subtree from duplicate collection while keeping the `InkWell` semantics and focus node.
- Extended the flyout regression to assert one `Line (L)` name, button role, tap action, and a minimum 44 px target after the item is scrolled into view.
- Release-browser verification now exposes a single name and button per Shapes & Links item. `Line (L)` is tabbable (`tabindex=0`), its visible target is 44 px after scrolling, and Enter activates the tool and closes the flyout.
- Final Flutter suite after the semantics/focus refinement: 2,833 passed, 7 skipped, 0 failed. The final canvas top-bar suite passed all 60 tests; focused analysis reported no issues.
- Full analyzer: 0 errors and warnings, with the same 29 pre-existing info-level findings in Notes; the command exits nonzero for those infos. Repository formatter passed across 1,041 files with 0 changes.
- For live verification, restarted the local QA app in release web-server mode on the same loopback origin after the debug server rendered a blank page following the DWDS connection failure. The local Supabase stack was reused without reset.
- Overall visual/accessibility sign-off remains open for the route-by-route light/dark, RTL, largest-text, reduced-motion, real screen-reader, switch-access, target-device, and browser-magnification review.

## Settings navigation semantics follow-up (2026-11-26)

- Removed the duplicate nested button semantics from the Settings section navigation. `AppInteractiveRow` now accepts an optional explicit semantic label/key and exposes one labeled, selected, actionable button while its `InkWell` continues to provide pointer and keyboard interaction.
- Set `AppInteractiveRow` to a 44 px minimum hit height and removed Settings navigation's single-line ellipsis so larger text can wrap. The refreshed Settings golden shows the expected compact 44 px rows without changing the panel width or route behavior.
- Added regression coverage for the Overview, Appearance, Accessibility, and Integrations actions, including label, button role, tap action, and minimum target size.
- Focused Settings suite passed: 12 tests, including its Blueprint golden and RTL/large-text layouts. Analyzer passed for the shared primitive, Settings screen, and Settings test files.

## Notes action target follow-up (2026-11-26)

- Split the note-opening button from the note-organization menu in each Notes library row. The full row still receives hover feedback, while the open action and popup menu are now separate semantic controls with independent hit areas.
- Added a widget regression that verifies both controls expose their own tap action. All 6 Notes library screen tests pass, and analyzer is clean for the screen and test.

## Release visual verification after latest UI changes (2026-11-26)

- The latest web release compiled successfully from the current source. The local Supabase status then became unavailable, and `supabase start` could not restore the stack because the Docker named pipe `npipe:////./pipe/kiri` was absent. The browser could not connect to the temporary web-server after its process exited; no database reset or production connection was attempted.
- The Settings golden was visually inspected after the 44 px row update. Live release review of the latest Settings/Notes changes and the full route/theme/direction/text-scale/motion matrix remains open; the prior canvas release smoke remains documented above.

## AI mask editor token and typography follow-up (2026-11-26)

- Followed Impeccable's Operate-mode design guidance and Flutter design-system/accessibility references; the established Varian blueprint remains the visual authority.
- Replaced remaining local text sizes in the Drawing Studio dialogs/top bar, reference window, video player, and AI workflow dialogs with `AppTypography` roles.
- Routed the AI mask editor canvas, grid, selection, and erase colors through `AppTokens`. Its painter now repaints when those semantic colors change.
- Added a Blueprint golden for the mask editor and visually inspected it at 1,000 × 800. The dialog uses the existing compact controls and tokenized canvas palette.
- Focused AI, Drawing Studio, reference-window, time-lapse, and video-player validation passed: 31 tests. Analyzer reported no issues in all seven changed Dart files.
- Full formatter passed across 1,041 Dart files with 0 changes. Full Flutter suite passed with coverage: 2,836 passed, 7 skipped, 0 failed. The skipped cases are guarded live-provider or native-codec checks unavailable to this runner.
- Full analyzer reported 0 errors and 0 warnings; the same 29 existing info findings remain in Notes, so the command exits nonzero. The latest release web build compiled successfully in 85.2 seconds.
- Interactive authenticated browser QA remains open because the local Supabase stack cannot start without Docker named pipe `npipe:////./pipe/kiri`. No production backend was contacted. The route/theme/direction/text-scale/reduced-motion and real-device assistive-technology review is still required for design sign-off.

## App chrome token audit and validation (2026-11-26)

- Completed the remaining app-chrome pass: secure-share watermark typography and opacity now use named tokens; image-crop and compact canvas overlays use the theme scrim; the canvas theme swatch uses its semantic handle color; and PDF sidebar labels use the shared typography scale.
- Media timeline waveform and marker colors now come from `AppTokens`, and the painter repaints when either color changes. The PDF viewer's independent light/dark display mode and saved annotation colors remain unchanged because they describe viewer/document state.
- Kept time-lapse playback at its existing 120 ms frame cadence as an operational playback interval rather than coupling it to UI motion tokens.
- The font scan found `google_fonts` in `NodePainter._resolveTextStyle`, where it renders font families saved in user canvas content. I left that document-rendering path intact to preserve authored typography; bundling that font set is a separate migration from app-chrome typography.
- Full Flutter suite passed: 2,836 passed, 7 skipped, 0 failed. This includes the repository's widget and golden tests. Focused analyzer checks reported no issues for the changed implementation and design-system test files.
- Full analyzer reported 0 errors and 0 warnings; the same 29 info-level Notes findings remain and make the command exit nonzero. Repository formatting passed across 1,041 Dart files with 0 changes. `AGENTS.md` link validation and all 3 Markdown checker tests passed.
- Release web build succeeded in 76.6 seconds; the Wasm dry run also succeeded.
- Authenticated live-browser and target-device visual/accessibility sign-off remain open. The local Supabase stack is unavailable because Docker's `npipe:////./pipe/kiri` named pipe is missing; no production backend was contacted. Light/dark, RTL, large text, reduced motion, screen-reader, switch-access, device, and web magnification review remain outstanding.

## Component and minimap semantic styling follow-up (2026-11-26)

- Replaced the component editor's generic glyph with the shared vector icon family: master components use `widgets_outlined`, while instances use `link_outlined`, both at the shared regular icon size.
- Minimap node marks now use semantic Blueprint ink roles instead of raw node-type colors. Persisted canvas object colors remain untouched. Documented this app-chrome rule in `MASTER.md`.
- Focused regression validation passed: minimap tests (7/7), component editor tests (3/3), and analyzer checks for the affected widgets and tests.
- Full Flutter suite after this follow-up: 2,838 passed, 7 skipped, 0 failed.
- Full analyzer: 0 errors and 0 warnings; the same 29 existing info-level findings remain in Notes, so the command exits nonzero for those infos.
- Repository format check: 1,041 Dart files checked, 0 changed. Release web build completed successfully.

## Compact settings menu and final token polish (2026-11-26)

- Capped the canvas Settings popover at `AppOverlaySize.menuMaxHeight` (360 px) and kept its contents scrollable so the full Preferences section remains reachable in shorter viewports.
- Changed the AI warning/status action to a ghost treatment so warning text remains legible without sitting on the periwinkle primary fill.
- Reviewed the release web preview at 1,280 × 900: the Settings menu stays within its 360 px cap and scrolls; the AI status label is readable. This preview used loopback configuration and did not contact production services.
- Automated validation remains green for tests and formatting. The analyzer result is unchanged: 0 errors, 0 warnings, and 29 existing Notes infos.

## Final audit state (2026-11-26)

- The cross-feature implementation pass covers shared theme/tokens/primitives and the principal workspace, canvas, auth, Settings, AI, diagram/chart, drawing, document, media, collaboration, presentation, import/export, and governance surfaces. Existing project behavior and authored canvas/document styling were preserved where raw colors or fonts represent user content.
- Automated verification for this pass: 2,838 Flutter tests passed, 7 skipped, 0 failed; formatter checked 1,041 Dart files with 0 changes; the release web build succeeded. The full analyzer reported 0 errors and warnings, with 29 existing Notes info findings.
- Analyzer was rerun after the final UI follow-up: it exits 1 only for those 29 Notes infos (missing `@override`/initializing-formal annotations, brace/style suggestions, redundant imports, and two test constructor suggestions). There are no analyzer errors or warnings. `git diff --check` reported no whitespace errors; `AGENTS.md` link validation and all 3 Markdown checker tests passed.
- Visual review evidence includes release-browser checks for the canvas workspace, Settings, responsive AI composer, and flyout semantics. It does not cover every reachable route and dynamic state across both themes, LTR/RTL, largest text, and reduced motion.
- **Verdict: NOT signed off.** Remaining review needs the complete route/state matrix and a real target-class device pass with screen reader and switch access. The interactive authenticated local QA path is currently unavailable because Docker's `npipe:////./pipe/kiri` named pipe is missing; no production backend was contacted. Browser magnification and native assistive technology also require suitable runtime/device access.

## DOCX typography and mobile accessibility follow-up (2026-11-26)

- DOCX preview text now uses `AppTypography.body` and preserves the shared Inter family, 13.5 px body size, and 1.5 line height. The preview widget test asserts all three values.
- Full Flutter suite after the typography change: 2,838 passed, 7 skipped, 0 failed. Repository format check: 1,041 Dart files, 0 changes. Release web build and Wasm dry run passed. Full analyzer: 0 errors and warnings; 29 existing info-level Notes findings remain.
- Reviewed the release canvas at 1,280×900 and 390×844. The canvas remains the primary surface; the tool dock and zoom/minimap controls fit at both sizes. Settings Accessibility was reviewed at 1,280×900 with the shared Blueprint surfaces and compact section navigation.
- Mobile Lighthouse snapshot scored Accessibility 93/100 (25 audits passed, 1 failed). Its sole failure is `meta-viewport`: the Flutter 3.44.8 full-page engine replaces `web/index.html`'s viewport declaration with `maximum-scale=1.0, user-scalable=no`. The local SDK source confirms this behavior in `full_page_embedding_strategy.dart`; current Flutter documentation describes a later engine behavior that permits zoom. No brittle runtime override or SDK patch was added because it can conflict with the canvas touch-action/gesture path. Keep browser magnification in the release gate until a supported engine/embedding change is evaluated.
- Browser snapshot still exposes Flutter's off-screen “Enable accessibility” placeholder instead of a usable semantics tree. The visual browser pass found no console errors or warnings; Chrome reported one `Intl.v8BreakIterator` deprecation issue in generated `main.dart.js`. No Supabase requests were observed.
- Appearance now exposes the existing palette selector and persists through `appColorThemeProvider`. Integrations remains an explicit empty state because no integration controls or providers exist.
- Authenticated local Supabase QA and target-device screen-reader/switch-access checks remain unavailable. Docker cannot connect to `npipe:////./pipe/kiri`; no production backend was contacted. The route/theme/direction/text-scale/reduced-motion matrix and target-device accessibility review remain open, so the overall verdict stays **NOT signed off**.

## Impeccable adaptive review supplement (2026-11-26)

Scope is the desktop-first adaptive Flutter editor, its shared theme/primitives, the existing cross-feature audit in this log, and release web views at 1,280×900 and 390×844. Native device testing and the full route/state matrix were not available.

| Dimension | Score | Evidence |
|---|---:|---|
| Accessibility | 2/4 | Accessibility preferences and semantic widget coverage exist, but browser magnification is disabled by Flutter 3.44.8 and real assistive-technology validation is open. |
| Performance | 3/4 | Release web build and Wasm dry run pass; no frame-time profile was captured. |
| Appearance and theming | 3/4 | Shared Blueprint tokens, ThemeData, ThemeExtension, Inter, and reusable primitives cover the main surfaces; remaining raw values are chiefly canvas/document content. |
| Platform conformance | 3/4 | Compact Flutter/Material controls and canvas-specific tool patterns fit the desktop editor; native input and assistive behavior still need a device pass. |
| Adaptivity | 3/4 | Responsive widget coverage and desktop/mobile web captures pass; no phone/tablet/desktop hardware matrix was run. |
| **Total** | **14/20** | **Good, provisional; not a release sign-off.** |

### Priority findings

- **[P1] Mobile browser magnification is blocked.** `meta-viewport` fails Lighthouse because Flutter 3.44.8's full-page embedder inserts `maximum-scale=1.0, user-scalable=no`. This blocks browser pinch zoom for low-vision users (WCAG 2.2 SC 1.4.4). Evaluate a supported Flutter engine or embedding change before release; do not patch the SDK or add an unverified script workaround.
- **[P2] Screen-reader and switch access are not verified on target devices.** The browser snapshot exposed only Flutter's off-screen accessibility activation placeholder. Run the desktop assistive-technology and mobile TalkBack/VoiceOver checks when suitable devices are available.
- **[P2] Integrations has no controls yet.** Its section now uses a specific empty state so users can tell that integrations are not available. Add controls only when integration behavior and providers are defined.
- **[P2] Cross-route accessibility matrix remains open.** The full light/dark, LTR/RTL, large-text, and reduced-motion route/state sweep is still required before sign-off.

### Strengths

- The Blueprint surface and floating dock make the canvas the dominant work area while keeping tool access compact.
- Shared spacing, typography, radius, motion, and semantic color roles reduce divergence across canvas, Settings, dialogs, and tool panels.
- The responsive composer and panel work include narrow-window, short-height, keyboard, focus, and semantic regression coverage.

Impeccable context and the adaptive native audit guidance were used. The bundled CLI exposes `detect` but has no `audit` or `critique` subcommand (`audit .` returns `Unknown command`); the web detector was not run because its native/adaptive guidance marks markup scans as inapplicable. Lighthouse provided the browser accessibility evidence above.

## Compact controls and verification follow-up (2026-11-26)

- Aligned the compact top-bar actions: a single action sits at the trailing edge, while multiple actions retain horizontal scrolling. Added layout regression coverage for both cases.
- Made `BlueprintPaperTexture.preload` available to golden setup so captures wait for the blueprint texture. Refreshed the Auth, Home, workspace smoke, and Settings goldens.
- Appearance uses the existing palette selector; Integrations presents a clear empty state until integration behavior exists.
- At this checkpoint, the Flutter suite had 2,844 passed, 7 skipped, and 0 failed. Dart formatting checked 1,041 files with no changes. The full analyzer reported 0 errors and warnings; the same 29 Notes info findings remained and caused a nonzero exit.
- Release web build and Wasm dry run passed. Python worker suite passed 16 tests at 67% coverage. Markdown link validation and its 3 unit tests passed. `git diff --check` passed for tracked changes.
- Release browser review covered 1,280 × 900 and 390 × 844. The reviewed app emitted no console errors or warnings; Chrome logged one generated-code deprecation issue and a Wasm fallback message. A debug `flutter run -d web-server` session rendered the UI but DWDS reported an injected-script type error (`_JsonMap` where `List<Object?>` was expected); the release build did not reproduce an app runtime error.
- The local authenticated QA path remains unavailable because Docker cannot access `npipe:////./pipe/kiri`. No production backend was contacted. The full route/theme/direction/text-scale/reduced-motion review and native screen-reader/switch-access review remain outstanding.
- `pubspec.lock` has dependency-resolution changes alongside the current `pubspec.yaml` edits. It was inspected and preserved; it was not reverted as an unrelated user change.
- **Verdict remains NOT signed off.** Automated checks and the scoped browser review are evidence for this implementation pass, not a substitute for the outstanding route and target-device accessibility matrix.

## Large-text shared-control follow-up (2026-11-26)

- Removed single-line ellipsis from shared popup/context-menu labels and the compact menu trigger. Long action names now wrap, and the menu entry grows to fit rather than reducing the label.
- Removed the `maxLines`/`overflow` escape hatch from `UiBadge`; status badges and AI provider badges can expand and wrap. Palette descriptions in the color-theme dialog now wrap too.
- Added design-system regressions at 2× text scaling for a badge, a long action-menu label, and all palette descriptions. The menu regression verifies the entry grows beyond its minimum hit height.
- Focused validation passed: design-system suite 50/50; AI panel and canvas context-menu suites 23/23. Focused analyzer passed for the three changed Dart files.
- Full repository format check passed: 1,041 Dart files, 0 changed. Full Flutter suite with coverage passed: 2,846 passed, 7 skipped, 0 failed. Full analyzer remains at 0 errors/warnings and the same 29 Notes infos.
- Release web build passed in 108.9 seconds, including the Wasm dry run. Chrome review covered the canvas at 1,280 × 900, the editor menu at desktop width, and Settings/palette dialog at an emulated 390 × 844 viewport with dark scheme and reduced motion. Long palette descriptions remained visible; no console errors or warnings appeared. Text scaling at 2× was verified in widget tests, not in the browser capture.
- The complete route/state/theme/direction/text-scale/motion screenshot matrix, magnification workaround, authenticated local flow, and native assistive-technology pass remain open. The release verdict remains **NOT signed off**.

## Inspector large-text reflow follow-up (2026-11-26)

- Updated the multi-selection inspector header to reflow its actions instead of shrinking text. The selection label and Group action now wrap naturally at compact widths and 2x text scaling.
- Added regression coverage for text scaling, absence of `FittedBox` in the header, minimum hit size for Group, action reachability, and panel bounds. No inspector action behavior or selection state changed.
- Focused validation passed: inspector suite 36/36 and analyzer on the inspector widget/test with no issues. Full Flutter suite passed: 2,846 passed, 7 skipped, 0 failed.
- Repository formatting checked 1,041 Dart files with no changes. Full analyzer found 0 errors and warnings plus the same 29 existing Notes info findings. Markdown link check, its 3 unit tests, and `git diff --check` passed.
- This incremental check does not close the previously documented route/theme/direction/text-scale/motion screenshot matrix or native assistive-technology review. Overall verdict remains **NOT signed off**.

## Offline canvas font follow-up (2026-11-26)

- Replaced runtime `GoogleFonts` calls in the canvas painter with registered local font families. Inter, Roboto, Poppins, Fira Code, Caveat, and Playfair Display remain available under their existing names, including the Poppins weight/italic variants.
- Bundled the font files and their SIL Open Font Licenses. New Google Fonts assets are pinned to repository commit `6ebe737e44fd64ee736bbc6feed6136a6dbfd222`; the Inter asset and license remain unchanged. Removed the now-unused `google_fonts` dependency.
- The full local font set adds about 5.3 MB of TTF assets, keeping all canvas font choices available offline and avoiding runtime font downloads.
- Added coverage that loads representative local font assets and all six license entries, then paints text for every available family. Focused canvas/design-system validation passed 92/92.
- Full Flutter suite after the font change: 2,847 passed, 7 skipped, 0 failed. Full analyzer remains at 0 errors/warnings and the same 29 Notes info findings. Formatting checked 1,041 files with no changes; `flutter pub get --enforce-lockfile` passed.
- Release web build and Wasm dry run passed. The font-bundling gate passed. The generic raw-value gate is not a reliable pass/fail gate for this repository: it treats the documented token source `lib/app/theme.dart` as a violation and also matches technical durations and persisted canvas-content styling. Its findings still require scoped UI review; this run is not recorded as a clean gate.
- The app-wide release screenshot matrix, route/state inventory, and native screen-reader/switch-access pass remain open. Overall verdict remains **NOT signed off**.
- Follow-up: added the variable Inter italic companion from the same pinned Google Fonts commit. The font-asset/painter test passed 3/3, the focused analyzer found no issues in the five affected Dart files, and the release web build after this addition passed in 80.3 seconds.

## Route, accessibility, and final validation follow-up (2026-11-26)

- Confirmed the primary creative user context as a desktop-first collaborative editor for general creative practitioners. This keeps the canvas first and uses progressive disclosure for workspace, layer, inspector, and tool panels.
- Inventory found 21 production `GoRoute` path declarations: canvas/library (5), Settings (2), Notes (7), auth (3), and collaboration/share (4). Production-router tests cover the guest canvas, capture-to-project handoff, guarded auth redirects, meeting routes, project-role redirect, and published sharing. Settings, Notes, auth, meeting, and share features also have direct widget/regression tests. The repository does not yet contain screenshots for every route/state combination.
- Inspected the current Blueprint goldens for the workspace landing, Settings overview/appearance, and AI mask editor. They reflect the shared palette, typography, compact controls, and panel surfaces. These captures do not prove live route behavior or device accessibility.
- A source scan found 169 `TextOverflow.ellipsis` occurrences across `lib/`; this is a candidate list, not a count of defects. Canvas/document content and constrained data labels need individual review, while app-control labels must reflow at large text. The Layers row was fixed in this pass: its full name now wraps at 2× text scale, while the locked indicator and full semantic label remain. Three `FittedBox` matches are viewport/object fitting paths, not text-label scaling.
- Focused Layers regression passed 6/6. Full Flutter suite after the UI change passed: 2,848 passed, 7 skipped, 0 failed. Repository formatting checked 1,041 Dart files with 0 changes; full analyzer reported no issues.
- Release web build after the Layers change succeeded in 87.5 seconds, including the Wasm dry run.
- Python worker suite passed 16 tests with 67% coverage against the 60% gate using a temporary Python 3.12 environment. `AGENTS.md` link validation and all 3 Markdown checker tests passed. `git diff --check` passed with only existing LF-to-CRLF notices.
- Local visual QA was attempted through `tool/run_flutter_local_qa.ps1`. It stopped before Flutter launch because Docker could not connect to `npipe:////./pipe/kiri`; this was confirmed with `docker info`. No production URL or credentials were used.
- **Verdict: NOT signed off.** The complete route/state × light/dark × LTR/RTL × large-text × reduced-motion screenshot matrix, remaining ellipsis classification, browser magnification follow-up, and real-device screen-reader/switch-access pass remain open.
 
## Final validation after latest UI changes (2026-11-26)

- Repository format check passed: 1,041 Dart files, 0 changed. flutter analyze completed with no issues.
- Full Flutter suite with coverage passed: 2,851 passed, 7 skipped, 0 failed. Skips remain guarded native/plugin runtime checks.
- Release web build passed in 89.2 seconds with the Wasm dry run. The preview build used SUPABASE_URL=http://127.0.0.1:54321 and a local placeholder publishable key; it did not use production backend configuration.
- Rendered the release build through a loopback-only static server and inspected the canvas at 500 x 844 and 1,280 x 900. The app chrome and compact bottom tool dock remained in bounds; the browser reported no console errors or warnings. Network inspection showed local build assets and the Flutter CanvasKit CDN asset, with no Supabase/backend request.
- The Chrome accessibility snapshot still exposes Flutter's off-screen "Enable accessibility" placeholder rather than the app semantics tree. Lighthouse snapshot did not return before the inspection timeout. The Flutter 3.44.8 browser magnification limitation remains documented above.
- A fresh source scan counts 154 remaining TextOverflow.ellipsis uses. This is a review backlog, not a defect count; canvas/document content, identifiers, and compact labels need classification in the outstanding large-text route matrix.
- Worker suite passed 16 tests with 67% coverage under Python 3.12.13. AGENTS.md link validation and its 3 unit tests passed.
- Native CUA was unavailable because its Windows pipe could not connect. The Chrome DevTools browser session rendered the loopback release build successfully. The existing local Settings QA tab did not respond to screenshot capture.
- No local authenticated flow was run because Docker remains unavailable at npipe:////./pipe/kiri; no production backend was contacted. Route/state screenshots, the full theme/direction/text-scale/reduced-motion matrix, browser magnification, and target-device screen-reader/switch-access checks remain open.
- Verdict: NOT signed off. Automated checks are green; the outstanding visual and device-accessibility matrix still gates final sign-off.

## Compact media and chart text follow-up (2026-11-27)

- Kept full values available for PDF outline titles, annotation quotes and notes, viewer file names, page metadata, and render/load error details when their visible text is clipped. Long load-error content scrolls inside the viewer instead of forcing a tall fixed column.
- Audio track titles and artist metadata now expose their full values in both compact and regular cards. Chart titles and series names expose their full values while chart sizing and category rendering remain unchanged.
- Added regressions for long PDF outline/annotation text, PDF file details and load errors, compact audio metadata, and long chart titles/series. Combined focused suites passed 26/26.
- Full Flutter suite with coverage passed: 2,879 passed, 7 skipped, 0 failed. Skips are guarded environment-dependent integration checks.
- Full analyzer passed with no issues. Repository formatting checked 1,044 Dart files with 0 changes. `git diff --check` passed; Git reported line-ending normalization notices on touched Dart files.
- A fresh scan found 130 `TextOverflow.ellipsis` occurrences across 60 Dart files. This is a candidate list, not a defect count; canvas content, compact metadata, and controls still need individual review. Chart axis labels were not given repeated hover tooltips because the chart library builds multiple tick widgets for a category; the complete text remains on the rendered label.
- This batch did not include a new rendered browser/device review. The full route/state, light/dark, LTR/RTL, large-text, reduced-motion, browser magnification, and real-device assistive-technology checks remain open. Verdict remains **NOT signed off**.

## Notes Canvas card labels follow-up (2026-11-27)

- Added full-value tooltips to bounded Notes Canvas note-card titles and IDs. Card size, title line limit, and existing Open note behavior remain unchanged; the body preview remains a bounded content excerpt.
- Added a widget regression for a long note title and note ID. The focused Notes Canvas screen suite passed 3/3.
- Refreshed `docs/ui-text-overflow-audit-2026-11-26.txt` from `TextOverflow.ellipsis` occurrences only: 130 matches across 60 Dart files. This is an index of candidates, not a defect count; source-by-source classification remains open.
- `flutter analyze --no-pub` passed with no issues. `dart format --output=none --set-exit-if-changed lib test tool` checked 1,044 files with no changes. `flutter test --no-pub --coverage` passed: 2,881 passed, 7 environment-guarded skips, 0 failures.
- The release web build passed with empty Supabase defines. Isolated Chrome rendered the Canvas shell at 1,440×900 and emulated 390×844 with no console errors/warnings and no backend requests. The live accessibility snapshot still shows only Flutter's accessibility placeholder; authenticated routes and the full route/state/theme/direction/text-scale/reduced-motion and target-device accessibility matrices remain open. Verdict stays **NOT signed off**.

## Map and Drawing Studio compact labels follow-up (2026-11-27)

- Added full-value tooltips to map preview location titles, map search result names, and the Drawing Studio preset summary. Their bounded layout and selection/edit actions remain unchanged.
- Focused map and Drawing Studio suites passed 27 tests. Full analysis and formatting passed; the complete Flutter suite passed 2,881 tests with 7 environment-guarded skips. Release web build also passed with empty Supabase defines.
- Chrome review at 1,440×900 and emulated 390×844 showed compact Canvas shell bounds, with no console errors/warnings or backend requests. The page still exposes Flutter's web accessibility placeholder instead of the app semantics tree; route/state and physical-device accessibility reviews remain open.

## Bounded Canvas and model-preview labels follow-up (2026-11-27)

- Added full-value tooltips to frame preset names, variant names, vector-path action names/descriptions, 3D model names, and retry text while preserving compact layout and existing selection/insertion/retry behavior.
- Focused frame, variant browser, vector-path tools, and Model3D suites passed 26 tests. Full validation passed: repository formatting checked 1,044 Dart files with no changes; analyzer found no issues; the full Flutter suite passed 2,881 tests with 7 environment-guarded skips; worker suite passed 16 tests at 67% coverage; Markdown checks, 3 checker tests, and `git diff --check` passed. Release web build passed in 87.0 seconds with empty Supabase defines and a successful Wasm dry run. Chrome review at 1,440x900 and 390x844 found no console errors or Supabase requests; it recorded the `Intl.v8BreakIterator` deprecation and Wasm storage fallback. The web accessibility snapshot still exposes Flutter's placeholder rather than app semantics. Authenticated route and physical-device accessibility review remains open.
- The current `TextOverflow.ellipsis` source index contains 130 occurrences across 60 Dart files. The audit table is reconciled to the latest per-feature counts; the queue remains under occurrence-level review.
- Overall release verdict remains **NOT signed off** while route/state, preference-matrix, authenticated local, and target-device accessibility evidence remains incomplete.

## Auth route review and semantic regression (2026-11-27)

- Added semantic-label regression coverage for the Email and Password controls plus full-value template-card name/category tooltips in test/features/auth/auth_screen_test.dart. Focused Auth tests passed 19/19; focused analysis and formatting passed.
- Reviewed isolated release /auth at 390 x 844 and 1,440 x 900. The page remained in bounds, the template carousel remained available, and Chrome showed no console errors or Supabase requests.
- Emulated light color scheme still rendered dark, consistent with a persisted app theme preference; light-theme verification remains open until the preference is reset.
- Chrome accessibility snapshot exposed Flutter placeholder rather than the application semantics tree. Physical-device screen-reader/switch-access coverage and authenticated route review remain open.
- Stopped the loopback-only preview server. Verdict remains NOT signed off.

## Template picker description accessibility (2026-11-27)

- Template card semantics now include the complete description, and the truncated visible preview has a full-value tooltip. The three-line preview size, card layout, and selection behavior remain unchanged.
- Focused template-picker tests passed 5/5; Auth tests passed 19/19. The full Flutter suite after both changes passed 2,884 tests with 7 environment-guarded skips.
- Full analyzer and repository formatting passed after both changes; formatter checked 1,044 Dart files with no changes.
- Release web build after both tooltip/semantics changes passed in 80.8 seconds with empty Supabase URL/key defines. Isolated Chrome review at 1,440 x 900 and 390 x 844, plus the empty Canvas root at 929 x 720, found zero console errors/warnings or Supabase requests. Flutter accessibility placeholder remained outside the viewport, so the live app semantics tree could not be inspected. Route-wide visual and target-device assistive-technology review remains incomplete. Verdict remains NOT signed off.

## Shared design token parity (2026-11-27)

- Replaced literal `ThemeData` font sizes with semantic `AppTypography` values. Progress-indicator size/stroke/linear height and primary-action, ambient, and popover shadow geometry now read shared tokens without changing their rendered measurements.
- Added layout-grid, border, progress-indicator, elevation, stagger-step, and easing values to `design-system/varian/tokens.json` and `MASTER.md`. Removed the unused `AppMotion.swift` duration and `swiftCurve`; the active stagger and easing curves remain documented.
- Expanded the UI inventory's token contract. Added a test that checks blueprint colors, token-file dimensions, durations, easing curves, Material text styles, and rendered spinner geometry against Flutter runtime values; alpha conversion permits a one-channel rounding tolerance.
- Validation passed: design-system suite 56/56; full analyzer found no issues; formatter checked 1,049 Dart files with no changes; full Flutter suite passed 2,933 tests with 7 environment-guarded skips. The Python 3.12 worker suite passed 16/16 at 67% coverage; Markdown links passed for five documents, link-checker tests passed 3/3, and `git diff --check` passed.
- This pass centralizes runtime values and verifies parity; it does not close the full app audit. Authenticated route/state and preference-matrix review, touch-device magnification/Canvas gestures, and physical screen-reader/Switch Access review remain open. Overall status remains **NOT signed off**.

## Typography token parity (2026-11-27)

- Added machine-readable line-height and letter-spacing roles to `tokens.json` and documented them in `MASTER.md`. `AppTypography` now owns the theme text metrics, shared primitive tracking, brand wordmark metrics, and Inspector section-label tracking.
- Replaced 71 repeated Inspector label literals and normalized three wider Inspector outliers (`1.1` to the established `0.4` label value). Preserved document/canvas payload letter spacing because it is user content, not app chrome.
- Extended the runtime token contract to compare line-height/tracking values and Material text styles with the design source. Focused Design System and Inspector tests passed 91/91; full analyzer passed; formatting checked 1,049 Dart files with no changes; the full Flutter suite passed 2,933 tests with 7 environment-guarded skips.
- The screenshots reviewed for this pass show the empty Canvas shell, not a selected-object Inspector. They verify shell bounds only; selected Inspector typography still needs a rendered-state review. Full route/state and preference matrices, touch hardware, and physical assistive-technology evidence remain open. Overall status remains **NOT signed off**.

## Canvas cloud notice placement - 2026-11-27

- Canvas routes now place the cloud status notice inside `CanvasEditorSurface` at every breakpoint. The existing panel-aware insets keep it below the project header and clear of the bottom tool flyouts; non-Canvas routes retain their global notice placement.
- Added desktop placement coverage and an interaction regression that opens the real Shapes & Links flyout at 1,440×900 and asserts that its surface does not overlap the notice.
- `flutter test --no-pub test/app/runtime_bootstrap_test.dart test/features/canvas/canvas_top_bar_test.dart` passed 88 tests. The full `flutter test --no-pub --coverage` run passed 2,934 tests with 7 environment-guarded skips. `flutter analyze --no-pub`, repository formatting (1,049 files), and `git diff --check` passed.
- The Web release built with empty Supabase defines and its Wasm dry run passed. Playwright captures at 1,440×900 and 390×844 show the notice below the Canvas header with the tools dock clear; all local font and script requests returned 200, with no browser errors, warnings, or Supabase requests. Captures: [desktop](../../artifacts/varian-release-cloud-notice-desktop-2026-11-27.png) and [compact](../../artifacts/varian-release-cloud-notice-compact-2026-11-27.png).
- This resolves the Canvas notice overlap finding; it does not complete the whole-app audit. Authenticated route/state and preference matrices, touch-device magnification and Canvas gestures, and physical screen-reader/Switch Access checks remain open. Overall status remains **NOT signed off**.

## Diagram palette geometry token — 2026-11-28

- Added `AppCanvasPaletteSize.diagramShapeItemHeight` as the single 80 px source for the Diagram shape tile minimum height and its drag preview. The rendered geometry is unchanged.
- Mirrored the component token in `tokens.json` and `MASTER.md`, added it to the runtime-token parity contract, and asserted the measured widget height in the Diagram palette fixture.
- Design System and Diagram suites passed 64/64; Flutter analyzer found no issues; targeted Dart formatting reported no changes. The full Flutter suite and release build were not rerun for this token-only change. Overall audit remains **NOT signed off**.

## Shared Chart palette header — 2026-11-28

- Replaced Chart's local header typography with the shared `UiSectionHeader` used by the Diagram palette. The type count remains aligned in the same row.
- Added widget coverage for the shared header primitive and `AppTypography.sectionHeaderTracking`; the Design System, Diagram, and Chart suites passed 72/72, and `flutter analyze --no-pub` found no issues.
- Release Web preview at 1,440×900 showed the header aligned with the type count and the flyout clear of the Canvas toolbar. The browser had no errors or warnings and made no Supabase requests. Capture: `artifacts/varian-chart-palette-desktop-2026-11-28.png`.
- The prior full Flutter run remains 2,934 passed with 7 guarded skips; this focused pass did not rerun the full suite. Overall audit remains **NOT signed off**.

## Canvas palette geometry token parity — 2026-11-28

- Added runtime and machine-readable tokens for Diagram and Chart flyout dimensions, Diagram tile sizing, Chart tile width, and scrollbar-thumb radius. Existing values remain unchanged.
- Replaced matching local literals in both palettes and shared scroll primitives. The Design System contract now checks every added token, and Diagram/Chart widget fixtures use the same runtime values for bounds.
- Design System, Diagram, and Chart suites passed 72/72; analyzer found no issues; formatting checked seven targets, changing only the design-system test; token JSON parsed successfully. The full suite was not rerun. Overall audit remains **NOT signed off**.
