---
name: Varian
description: Neutral, desktop-first collaborative creative canvas studio powered by shadcn_flutter semantic tokens.
colors:
  primary: "#0f172a"
  primary-foreground: "#f8fafc"
  background: "#ffffff"
  foreground: "#020817"
  card: "#ffffff"
  popover: "#ffffff"
  secondary: "#f1f5f9"
  secondary-foreground: "#0f172a"
  muted: "#f1f5f9"
  muted-foreground: "#64748b"
  accent: "#f1f5f9"
  accent-foreground: "#0f172a"
  border: "#e2e8f0"
  input: "#e2e8f0"
  ring: "#020817"
  destructive: "#ef4444"
  destructive-foreground: "#f8fafc"
  info: "#e76e50"
  success: "#2a9d90"
  warning: "#e8c468"
  dark-background: "#020817"
  dark-foreground: "#f8fafc"
  dark-primary: "#f8fafc"
  dark-primary-foreground: "#0f172a"
  dark-secondary: "#1e293b"
  dark-muted-foreground: "#94a3b8"
  dark-border: "#1e293b"
  dark-ring: "#cbd5e1"
  dark-destructive: "#7f1d1d"
  scheme-slate: "#0f172a"
  scheme-zinc: "#18181b"
  scheme-neutral: "#171717"
  scheme-gray: "#111827"
  scheme-stone: "#1c1917"
  scheme-blue: "#2563eb"
  scheme-violet: "#7c3aed"
  scheme-rose: "#e11d48"
  scheme-orange: "#ea580c"
  scheme-green: "#16a34a"
typography:
  display:
    fontFamily: "Inter, SF Pro Text, Segoe UI, sans-serif"
    fontSize: "22px"
    fontWeight: 500
    lineHeight: 1.2
    letterSpacing: "-0.3px"
  headline:
    fontFamily: "Inter, SF Pro Text, Segoe UI, sans-serif"
    fontSize: "18px"
    fontWeight: 500
    lineHeight: 1.2
    letterSpacing: "-0.35px"
  title:
    fontFamily: "Inter, SF Pro Text, Segoe UI, sans-serif"
    fontSize: "17px"
    fontWeight: 600
    lineHeight: 1.25
    letterSpacing: "-0.2px"
  body:
    fontFamily: "Inter, SF Pro Text, Segoe UI, sans-serif"
    fontSize: "13.5px"
    fontWeight: 400
    lineHeight: 1.36
    letterSpacing: "-0.09px"
  label:
    fontFamily: "Inter, SF Pro Text, Segoe UI, sans-serif"
    fontSize: "12px"
    fontWeight: 500
    lineHeight: 1.3
    letterSpacing: "-0.02px"
  mono:
    fontFamily: "SF Mono, Consolas, Liberation Mono, Menlo, monospace"
    fontSize: "11.5px"
    fontWeight: 400
    lineHeight: 1.3
    letterSpacing: "0px"
    fontFeature: "tnum"
rounded:
  scrollbar-thumb: "2px"
  control: "8px"
  panel: "12px"
  dialog: "16px"
  pill: "999px"
spacing:
  xxs: "2px"
  xs: "4px"
  sm: "6px"
  md: "8px"
  lg: "12px"
  xl: "16px"
  page: "12px"
  page-wide: "16px"
components:
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.primary-foreground}"
    typography: "{typography.label}"
    rounded: "{rounded.control}"
    padding: "2px 8px"
    height: "30px"
  button-secondary:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.foreground}"
    typography: "{typography.label}"
    rounded: "{rounded.control}"
    padding: "2px 8px"
    height: "30px"
  button-outline:
    backgroundColor: "{colors.card}"
    textColor: "{colors.foreground}"
    typography: "{typography.label}"
    rounded: "{rounded.control}"
    padding: "2px 8px"
    height: "30px"
  button-ghost:
    backgroundColor: "transparent"
    textColor: "{colors.foreground}"
    typography: "{typography.label}"
    rounded: "{rounded.control}"
    padding: "2px 8px"
    height: "30px"
  button-destructive:
    backgroundColor: "{colors.destructive}"
    textColor: "{colors.destructive-foreground}"
    typography: "{typography.label}"
    rounded: "{rounded.control}"
    padding: "2px 8px"
    height: "30px"
  input-text:
    backgroundColor: "{colors.card}"
    textColor: "{colors.foreground}"
    typography: "{typography.body}"
    rounded: "{rounded.control}"
    padding: "6px 8px"
    height: "36px"
  surface-card:
    backgroundColor: "{colors.card}"
    textColor: "{colors.foreground}"
    rounded: "{rounded.panel}"
    padding: "8px"
  badge-outline:
    backgroundColor: "{colors.card}"
    textColor: "{colors.muted-foreground}"
    typography: "{typography.label}"
    rounded: "{rounded.pill}"
    padding: "4px 6px"
  badge-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.primary-foreground}"
    typography: "{typography.label}"
    rounded: "{rounded.pill}"
    padding: "4px 6px"
  choice-chip:
    backgroundColor: "{colors.card}"
    textColor: "{colors.muted-foreground}"
    typography: "{typography.body}"
    rounded: "{rounded.control}"
    padding: "6px 8px"
    height: "44px"
  choice-chip-selected:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.foreground}"
    typography: "{typography.body}"
    rounded: "{rounded.control}"
    padding: "6px 8px"
    height: "44px"
  nav-row:
    backgroundColor: "transparent"
    textColor: "{colors.muted-foreground}"
    typography: "{typography.body}"
    rounded: "{rounded.control}"
    padding: "8px"
    height: "44px"
  nav-row-selected:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.foreground}"
    typography: "{typography.body}"
    rounded: "{rounded.control}"
    padding: "8px"
    height: "44px"
---

# Design System: Varian

## Overview

**Creative North Star: "Neutral Precision Studio"**

Varian is a desktop-first collaborative creative canvas application whose interface stays quiet so user artwork, diagrams, notes, and layers remain the focal point. The application shell is built on `shadcn_flutter` (`^0.0.53`) with `ShadcnApp.router` at the root and a synchronized Material interop layer (`AppTokens.fromShadcn`) so every primitive, dialog, menu, and canvas dock resolves from one semantic color scheme.

The system defaults to crisp cool-gray Slate (`ColorSchemes.lightSlate` / `ColorSchemes.darkSlate`) with flat hairline-bordered surfaces, compact control heights, and uniform-stroke `LucideIcons`. Users customize palette, brightness mode (System / Light / Dark), corner radius multiplier (`0.0` to `1.0`), and interface scaling (`90%` to `110%`) directly inline in Settings with immediate visual feedback and zero nested-card clutter.

**Key Characteristics:**
- **Single semantic source:** `shadcnColorSchemeFor` drives both `shadcn.ThemeData` and `AppTokens.fromShadcn` across light and dark brightness modes.
- **Ten built-in palettes:** Slate (default), Zinc, Neutral, Gray, Stone, Blue, Violet, Rose, Orange, and Green selectable live inline in Settings or from the theme hover panel.
- **Configurable geometry and scale:** Runtime radius multiplier (`0.0`, `0.3`, `0.5`, `0.75`, `1.0`) and UI scaling (`0.9`, `1.0`, `1.1`) persisted per user/device.
- **Dense, accessible desktop craft:** Compact `30px`–`36px` visual controls paired with `44px` minimum hit targets, `2px` focus outlines, high-contrast overrides, and reduced-motion guards.
- **Uniform iconography:** `shadcn.LucideIcons` at `12px`–`24px` (`16px` default), replacing legacy Cupertino widgets and icons across the app.

## Colors

The palette is neutral-first by default (`Slate`), deriving all chrome surfaces, borders, text, and focus rings from `shadcn_flutter`'s semantic `ColorScheme` while keeping semantic status accents restrained.

### Primary
- **Deep Slate Ink** (`#0f172a` light / `#f8fafc` dark): Primary action fill (`scheme.primary`), active toggle tracks, active checkboxes, and cursor color. Paired with **Slate Paper** (`#f8fafc` light / `#0f172a` dark) as `primaryForeground` for crisp legibility.

### Secondary
- **Terracotta Info** (`#e76e50` light / `#2662d9` dark): Mapped from `scheme.chart1` to `AppTokens.info` for informational alerts and badges.
- **Teal Success** (`#2a9d90` light / `#2eb88a` dark): Mapped from `scheme.chart2` to `AppTokens.success` for confirmation alerts, status badges, and success toasts.
- **Ochre Warning** (`#e8c468` light / `#af57db` dark): Mapped from `scheme.chart4` to `AppTokens.warning` for caution banners and badges.
- **Signal Crimson** (`#ef4444` light / `#7f1d1d` dark): Mapped from `scheme.destructive` to `AppTokens.danger` for destructive buttons, validation errors, and error alerts.

### Neutral
- **Pure Studio Canvas** (`#ffffff` light / `#020817` dark): Root scaffold, canvas chrome backdrop, card surface (`scheme.background` / `scheme.card`), and popover surface (`scheme.popover`).
- **Midnight Ink** (`#020817` light / `#f8fafc` dark): Primary body text, headings, active navigation labels, and high-emphasis icons (`scheme.foreground`).
- **Cool Slate Muted** (`#64748b` light / `#94a3b8` dark): Secondary descriptions, inactive icons, placeholder text, and metadata (`scheme.mutedForeground`).
- **Mist Surface** (`#f1f5f9` light / `#1e293b` dark): Secondary buttons, muted chips, hover/selected navigation rows, and segmented control tracks (`scheme.secondary`, `scheme.muted`, `scheme.accent`).
- **Hairline Slate Border** (`#e2e8f0` light / `#1e293b` dark): `1px` panel outlines, input borders, and section dividers (`scheme.border` / `scheme.input`).
- **Focus Ring Ink** (`#020817` light / `#cbd5e1` dark): Selection highlight and `2px` focus border (`scheme.ring`).

### Selectable `shadcn_flutter` Palettes
Ten first-class palettes are exposed in `appColorThemeChoices` and rendered as dual-tone swatches in Settings:
- **Neutral families (`ColorSchemes`):** Slate (`#0f172a`, default), Zinc (`#18181b`), Neutral (`#171717`), Gray (`#111827`), Stone (`#1c1917`).
- **Accent families (`LegacyColorSchemes`):** Blue (`#2563eb`), Violet (`#7c3aed`), Rose (`#e11d48`), Orange (`#ea580c`), Green (`#16a34a`).

### Named Rules
**The Semantic Token Rule.** Feature widgets must read `context.appTokens` or `shadcn.Theme.of(context).colorScheme` rather than hardcoding hex colors or referencing `AppBrandColors` directly.

**The High-Contrast Escalation Rule.** When accessibility high-contrast mode is active (`AppTokens.forHighContrast`), both `panelBorder` and `textMuted` elevate to full `text` foreground contrast while preserving the active palette and status hues.

## Typography

**Display Font:** `Inter` (fallback: `SF Pro Text`, `Segoe UI`, `sans-serif`)
**Body Font:** `Inter` (fallback: `SF Pro Text`, `Segoe UI`, `sans-serif`)
**Label/Mono Font:** `SF Mono` (fallback: `Consolas`, `Liberation Mono`, `Menlo`, `monospace`) with tabular figures (`tnum`)

**Character:** Tightly tracked geometric sans-serif (`Inter`) calibrated for dense desktop inspector labels and compact headings, paired with tabular monospaced readouts for radius values, scaling percentages, and numeric metadata.

### Hierarchy
- **Display** (`500`, `22px`, `1.2` line-height, `-0.3px` tracking): Prominent view headers (`headlineMedium` / `AppTypography.displaySize`).
- **Headline** (`500`, `18px`, `1.2` line-height, `-0.35px` tracking): Page headers inside `AppPageHeader` (`headlineSmall` / `AppTypography.headingSize`).
- **Title** (`600`, `17px` large / `14px` medium / `13px` small, `1.25`–`1.3` line-height): Section headings (`titleLarge`), dialog and card titles (`titleMedium`), and control group titles (`titleSmall`).
- **Body** (`400`, `13.5px` default / `12.5px` small / `14px` large, `1.34`–`1.38` line-height): Descriptions, list items, settings copy, and input text. Editorial reading surfaces cap measure at `680px` (`AppLayoutGrid.editorialMeasure`).
- **Label** (`500`, `13px` control / `12px` label / `11.5px` metadata / `11px` compact): Button labels, form field labels, badges, tooltips, and menu section headers.
- **Mono** (`400`–`600`, `11.5px`–`12px`, `tnum`): Numeric theme readouts (`r 0.5`, `100%`), coordinates, and inspector values (`AppTypography.mono`).

### Named Rules
**The Tabular Readout Rule.** Every numeric readout, badge count, radius value, and scaling percentage uses `FontFeature.tabularFigures()` so live adjustments never jitter horizontal layout.

## Layout

Varian organizes space on a `4px` micro-unit (`AppLayoutGrid.unit`) and `8px` baseline (`AppLayoutGrid.baseline`) with compact gutters (`12px` default, `16px` wide). Page padding adapts by viewport width via `AppResponsive.pagePadding`: `8px` below `600px`, `12px` from `600px` to `1179px`, and `16px` horizontal / `12px` vertical at `1180px` and above.

- **Window breakpoints (`AppBreakpoints`):** `compact` (`600px`), `medium` (`840px`), `expanded` (`1180px`), `wide` (`1440px`), `ultraWide` (`1600px`), plus sub-component thresholds at `360px` (`compactPanelActions`) and `420px` (`compactStatusTabs`).
- **Settings & split workspace shell:** Above `840px` (`AppBreakpoints.medium`), Settings renders a centered two-column layout capped at `1440px` max width (`AppBreakpoints.wide`): a `220px` left navigation rail (`AppLayoutGrid.railWidth`), a `16px` (`AppSpacing.xl`) gap, and an expanded content surface. Below `840px`, `_SettingsNavigation` collapses into a compact horizontal scrollable pill strip (`settings-compact-nav-strip`) positioned `8px` (`AppSpacing.md`) above the content panel inside a single scroll view.
- **Interface scaling:** Users can scale interface density across three presets (`90%`, `100%` default, `110%`, clamped `0.85`–`1.15`) applied directly to `shadcn.ThemeData.scaling` and mirrored in the Settings live preview strip.
- **Header & action overflow:** `UiPageScaffold` fixes header height to `50px` (`44px` hit target + `6px` spacing) with a `1px` bottom border and optional collapsible action tray (`_UiCompactActionsMenu`) below `1180px`.

## Elevation & Depth

Static surfaces (`AppStyles.surface` and `UiSurface`) are completely flat at rest with **zero ambient drop shadow**, relying on `1px` hairline borders (`AppBorder.thin`) and tonal separation (`background` vs `muted`/`accent`). Drop shadows are reserved strictly for floating canvas docks, popovers, tooltips, and primary/outline button controls.

### Shadow Vocabulary
- **Dock / Secondary Control (`AppShadows.dock` / `AppShadows.secondaryControl`):** `0 1px 3px` (`6%`–`7%` light, `20%`–`22%` dark) for `AppFloatingBar`, outline buttons, and active tab pills.
- **Primary Action (`UiButton` primary):** `0 1px 2px` (`8%` light, `25%` dark) subtle lift on enabled primary buttons.
- **Popover (`AppShadows.popover`):** `0 4px 20px` (`8%` light, `36%` dark) + `0 12px 32px` (`4%` light, `22%` dark) for elevated floating menus and overlays.
- **Ambient Surface Helper (`AppShadows.ambient`):** `0 1px 2px` (`8%` raisedShadow) + `0 6px 16px` (`6%` raisedShadow) retained in `lib/app/theme.dart` for explicitly lifted containers; not applied to resting `UiSurface` panels.
- **Dialog Scrim (`showUiDialog`):** `raisedShadow` at `28%` alpha behind `shadcn.SurfaceCard` modals (`96%`–`97%` `panelElevated` fill).

### Named Rules
**The Hairline-First Rule.** Structural hierarchy between sidebars, panels, and settings sections is established with `1px` `border` hairlines and `muted` fills with zero resting drop shadow; elevation shadows are added only when a surface floats over canvas content or responds to elevation.

## Shapes

Corner geometry is parameterized by a user-selectable `radius` multiplier (`0.0`, `0.3`, `0.5` default, `0.75`, `1.0`) stored in `appThemeRadiusProvider` and passed into both `shadcn.ThemeData(radius:)` and `AppTokens.fromShadcn`:

- **Dynamic control radius:** `controlRadius = radius * 16` (`8px` at default `0.5`; `0px` sharp at `0.0`; `16px` soft at `1.0`) used by `UiButton`, `UiTextField`, `UiSelect`, `AppInteractiveRow`, and `_AppearanceChoiceSurface` controls.
- **Dynamic panel radius:** `panelRadius = radius * 24` (`12px` at default `0.5`; `0px` at `0.0`; `24px` at `1.0`) used by `UiSurface`, `UiCard`, `AppFloatingBar`, and context menus.
- **Fixed structural radii (`AppRadius`):** `dialog` (`16px`) for modal `UiDialog` and bottom sheets, `pill` (`999px`) for `UiBadge`, `UiTabs` tracks, mobile Settings navigation pills, and scrollbar thumbs, and `scrollbarThumb` (`2px`).
- **Stroke widths (`AppBorder`):** `1px` (`thin`) for all resting borders and dividers; `2px` (`focus`) for keyboard focus outlines and focused input rings; `1.5px` for selected Settings swatch/radius/scaling chips.

## Components

Every shared control wraps `shadcn_flutter` primitives inside `lib/app/widgets/ui_primitives.dart`, guaranteeing `44px` accessible hit targets, keyboard activation, and reduced-motion awareness (`AppMotion.durationFor`).

### Buttons
Compact, tactile controls built over `shadcn.Button` with `140ms` (`AppMotion.hover`) smooth transitions and subtle press compression (`scale(0.98)`, or `scale(0.95)` for icon-only).
- **Shape:** Dynamic `controlRadius` (`8px` default).
- **Sizes (`UiButtonSize`):** `xs` (`28px` height, `6px` H-pad), `sm` (`30px` default, `8px` H-pad), `md` (`34px`, `12px` H-pad), `lg` (`40px`, `16px` H-pad), always centered inside a `44×44px` minimum hit target.
- **Primary:** `accent` (`#0f172a`) fill, `accentForeground` (`#f8fafc`) text, subtle `0 1px 2px` shadow.
- **Secondary:** `accentSoft` (`#f1f5f9`) fill, `text` foreground, `1px` `panelBorder` at `70%` alpha.
- **Outline:** `panelElevated` (`#ffffff`) fill, `1px` `panelBorder` (darkens to `22%` text alpha on hover), subtle control shadow.
- **Ghost:** Transparent at rest, `5%` light / `8%` dark foreground tint on hover, zero shadow.
- **Destructive:** `danger` (`#ef4444`) fill with `accentForeground` text.
- **Focus & Disabled:** `2px` `accent` border overlay on keyboard focus; `48%` opacity muted foreground when disabled.

### Chips & Badges
Compact pill indicators (`UiBadge`, `999px` radius) and keyboard-focusable selection chips (`_AppearanceChoiceSurface` powering `_ThemeModePill`, `_ColorSchemeChip`, `_RadiusChoiceButton`, and `_ScalingChoiceButton`).
- **Badge Style:** `6px` horizontal / `4px` vertical padding, `1px` border, `11.5px` medium tabular text. Semantic variants (`success`, `warning`, `info`, `destructive`) blend `12%` status hue over `panel` with `48%` status border.
- **Appearance Choice Surfaces (`_AppearanceChoiceSurface`):** Dynamic `controlRadius` (`8px` default), `minHeight: 44px` (`AppControlSize.minimumHitTarget`), `8px` horizontal / `6px` vertical padding, `FocusableActionDetector` supporting `Enter`/`Space` activation, hover highlight (`accentSoft` or `65%` `panelElevated`), `2px` `selection` (`scheme.ring`) keyboard focus border, and `140ms` (`AppMotion.hover`) transitions. Selected state shifts to `accentSoft` fill (`panelElevated` on theme mode pills) + `1.5px` `ring` border (`1px` on theme mode pills) + `600` weight foreground text, plus `LucideIcons.check` on color scheme chips.

### Cards / Containers
Flat, hairline-bordered surfaces (`UiSurface`, `UiCard`, `UiDialog`, `UiAlert`) designed to frame controls without nested box clutter or resting drop shadows.
- **Corner Style:** `panelRadius` (`12px` default) for surfaces/cards; `16px` (`AppRadius.dialog`) for dialogs and picker sheets.
- **Background & Border:** `panelElevated` (`#ffffff` / `#020817`) with `1px` `panelBorder` and zero drop shadow on `AppStyles.surface` / `UiSurface`; dialogs use `shadcn.SurfaceCard` at `96%` opacity.
- **Internal Padding:** `8px` (`AppSpacing.md`) default on `UiSurface`, `16px` (`AppSpacing.xl`) on Settings content panels.

### Inputs / Fields
Crisp, single-line or expandable fields (`UiTextField`, `UiSelect`) built on `shadcn.TextField` and `MenuAnchor`.
- **Style:** `36px` minimum height (`AppControlSize.input`), `8px` horizontal / `6px` vertical padding, `panelElevated` fill, `controlRadius` (`8px`), `1px` `panelBorder`.
- **Focus:** `2px` `selection` (`scheme.ring`) border; cursor uses `accent`.
- **Disabled / Read-only:** `panel` background and muted foreground text (`48%` alpha on disabled select).

### Navigation
Adaptive Settings navigation (`_SettingsNavigation`) and pill-segmented tabs (`UiTabs`).
- **Desktop Sidebar Rail (≥840px):** Flat, borderless `220px` left rail of `AppInteractiveRow` items (`44px` minimum height, `controlRadius` `8px`, `16px` `LucideIcons`), transparent at rest, `panel` tint on hover, `accentSoft` fill + `600` weight foreground when selected, `2px` `accent` focus ring.
- **Mobile Compact Pill Strip (<840px):** Horizontal scrollable pill strip (`settings-compact-nav-strip`, `AppRadius.pill` `999px`) with `6px` (`AppSpacing.sm`) gaps, `14px` (`AppIconSize.compact`) `LucideIcons`, `44px` hit targets via `AppInteractiveRow`, `panelElevated` fill + `1px` `panelBorder` at rest, and `accentSoft` fill + `1px` `selection` border + `600` weight foreground when selected.
- **Segmented Tabs (`UiTabs`):** Pill track (`panel` fill + `1px` `panelBorder`) housing pill tabs where the active tab lifts to `panelElevated` with `secondaryControl` shadow and `600` weight text.

### Signature Components
- **Appearance Customizer (`_AppearanceSettingsPanel`):** Inline Settings surface combining the `System / Light / Dark` segmented toggle, an active-palette pill readout (`settings-active-palette-readout` with `16px` `_DualSchemeSwatch`, no redundant modal palette trigger), 10 dual-tone `shadcn_flutter` palette chips, 5 corner-radius buttons with live corner-glyph previews (`0.0`–`1.0`), 3 scaling buttons (`90%`–`110%`) — all built on the `44px` keyboard-focusable `_AppearanceChoiceSurface` — and a live token preview strip displaying Primary, Secondary, Muted surfaces and a tabular summary readout.
- **Floating Studio Bar (`AppFloatingBar`):** Compact `4px`-padded `panelElevated` toolbar with `panelRadius`, `1px` `panelBorder`, and `AppShadows.dock` used for canvas docks and the hover theme panel.
- **Landing Blueprint Theatre (`lib/features/landing/presentation/landing_screen.dart`):** The persuade surface (plus-host `/`, apex `/plus`) stages the real `CanvasScreen` as a perspective slab over a full-bleed blueprint grid field (`_BlueprintFieldPainter`, `tokens.canvasGrid` at `40px` step on `tokens.canvas`). The top bar is pinned as a viewport overlay outside the scroll view (reserving its flow height via a spacer, translucent `canvas` fill at `88%` alpha + `1px` `panelBorder` bottom hairline) so "Start creating" stays always visible; anchor scrolling lands targets below the bar. The colossal outlined `VARIAN` wordmark is stroke-only Inter `800` measured to fit one line (`ExcludeSemantics` — decorative only), layered behind the copy on desktop and given its own band on compact widths. The slab tilts in `Matrix4` perspective (`setEntry(3,2,0.0012)`), tracks the pointer on hover, and unfolds flat over the first `25%` of scroll progress; a viewport-pinned scroll cue fades out over the first `120px`. All transforms rest flat/plain under reduced motion. The live theme configure dock sits below the hero slab and drives the same `appColorThemeProvider` / `appThemeRadiusProvider` / `appThemeScalingProvider` as Settings. Tokens unchanged — this is an extension of the established world, not a new one.

## Do's and Don'ts

### Do:
- **Do** derive all application chrome colors from `shadcnColorSchemeFor` / `context.appTokens` and keep `ShadcnApp.router` synchronized with the Material interop `ThemeData`.
- **Do** use `shadcn.LucideIcons` at `AppIconSize` steps (`12px`, `14px`, `16px`, `20px`, `24px`) for all interface iconography.
- **Do** preserve `44px` (`AppControlSize.minimumHitTarget`) interactive hit targets and `2px` (`AppBorder.focus`) keyboard focus outlines on every custom control.
- **Do** gate every animation duration through `AppMotion.durationFor(context, ...)` so reduced-motion preferences collapse transitions to `Duration.zero`.
- **Do** bind control and panel corner radii to `tokens.controlRadius` and `tokens.panelRadius` so the Settings radius multiplier updates the whole workspace coherently.

### Don't:
- **Don't** import or reintroduce `cupertino_ui` widgets or `cupertino_icons`; all native chrome uses `shadcn_flutter` and `LucideIcons`.
- **Don't** hardcode hex colors inside feature screens or reference `AppBrandColors` directly outside `lib/app/theme.dart`.
- **Don't** stack nested bordered cards inside Settings panels; separate groups with `AppDivider` hairlines (`1px`) and `AppSpacing.lg` (`12px`) vertical rhythm.
- **Don't** add ambient or heavy drop shadows to static resting `UiSurface` panels; keep `AppStyles.surface` hairline-first and reserve `AppShadows.dock` and `AppShadows.popover` for floating bars, overlays, and dialogs.
