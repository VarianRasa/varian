# Varian Design System

**Product:** Cross-platform collaborative creative canvas editor  
**Visual direction:** Apple-inspired controls and materials, implemented with Flutter Cupertino APIs across web, Android, and Windows  
**Mode:** Operate — help people create, organize, and inspect canvas content  
**Brand reference:** `assets/image/Logo.png`  
**Code source of truth:** `lib/app/theme.dart` (`AppTokens`, `AppTheme`, and shared scale classes) and `lib/app/widgets/ui_primitives.dart`

## Visual direction

Use Apple-style hierarchy and restraint across every supported platform. Keep the canvas prominent, use neutral light and dark surfaces with clear theme-accent actions, and use translucent materials sparingly for floating controls. Preserve desktop precision, keyboard access, and compact canvas workflows on web and Windows. The Blueprint palette remains the Varian-branded option; Dark, Light, and System use neutral Apple-like surfaces. Use Flutter's built-in Cupertino theme and controls where they fit, with the shared Material theme providing matching styles for app surfaces and third-party widgets.

The default Blueprint palette is the brand palette. Midnight, Forest, Slate, Indigo, and Crimson are optional color variations; they keep the same spacing, typography, component, and motion rules.

## Color tokens

| Role | Value | Use |
|---|---|---|
| Brand navy | `#08124F` | On-accent text and logo reference |
| Workspace surface | `#10205F` | Default Blueprint canvas and primary palette swatch |
| Periwinkle | `#B6C2FF` | Primary action, selection, keyboard focus, and information state |
| Primary text | `#FFFFFF` | Main labels and controls on blue surfaces |
| Secondary text | `rgba(182, 194, 255, 0.8)` | Supporting labels on blue surfaces |
| Panel | `rgba(255, 255, 255, 0.12)` | Unraised panel body |
| Elevated panel | `#12246B` | Menus, dialogs, and opaque panel content |
| Panel border | `rgba(182, 194, 255, 0.21)` | Hairline separation and outlines |
| Paper texture highlight | `#FFFFFF` | Subtle finish across blueprint paper surfaces |
| Paper texture shade | `#000000` | Subtle finish across blueprint paper surfaces |
| Success | `#86EFAC` | Positive state |
| Warning | `#FDE047` | Caution state |
| Danger | `#FDA4AF` | Destructive or failed state |

Use `AppTokens` through `Theme.of(context).appTokens` or `context.appTokens`. Keep document colors inside document payloads. New app surfaces and controls must not add one-off color literals.

Canvas minimap type marks use the semantic blueprint ink and highlight roles. The rendered canvas objects continue to use their persisted payload colors.

High-contrast mode keeps the selected palette and status colors, while raising muted text and panel outlines to the primary foreground color.

## Compact scales

### Spacing

Use the 4 px base rhythm. `xxs 2`, `xs 4`, `sm 6`, `md 8`, `lg 12`, `xl 16`; page gutters are `12` px, increasing to `16` px on wide screens. Use 24 px or more only for a deliberate page-level separation, never between tightly related inspector controls.

`AppLayoutGrid` uses a 4 px unit, 8 px baseline, 12/16 px layout gutters, 680 px reading measure, 220 px rail, and a 4:8 sidebar-to-main flex ratio.

### Typography

The secure-share watermark uses the 22 px display size and 2 px tracking, with opacity defined separately from modal overlays.

Use Inter for all interface text. Use the system monospace fallback only for IDs, coordinates, and technical values. Keep small metadata at 11–12 px, control labels at 12–13 px, body text at 13–14 px, compact section headings at 16 px, regular section headings at 17 px, and larger headings at 18 px. Use weight and spacing for hierarchy; avoid oversized display text inside the editor.

The shared sizes are compact metadata 11 px, metadata 11.5 px, label 12 px, body small 12.5 px, control label 13 px, body 13.5 px, section 14 px, compact heading 16 px, section heading 17 px, heading 18 px, and display 22 px.

`AppTypography` owns line height and tracking as well as font size. Keep repeated inspector section labels at 0.4 px tracking, menu group labels at 0.45 px, and the logo wordmark at 2.4 px. Theme text roles use line heights from 1.2 to 1.38; see `tokens.json` for the role-level values. Do not add local tracking values for repeated chrome labels.

### Shape and control sizes

| Token | Value |
|---|---:|
| Control radius | 8 px |
| Panel radius | 12 px |
| Dialog radius | 16 px |
| Scrollbar thumb radius | 2 px |
| Popover maximum height | 360 px; longer menus scroll within the popover |
| Compact control height | 28–30 px |
| Standard control height | 34–36 px |
| Comfortable touch control | 40 px |
| Minimum hit target | 44 px |
| Icon sizes | 12, 14, 16, 20, 24 px |
| Border | 1 px; use 2 px for keyboard focus |
| Diagram shape palette tile | 80 px minimum height, including drag preview |

### Canvas palette layout

The Diagram palette uses a 330 px maximum width, a 470 px preferred height, and 144 px maximum shape-tile width. The Chart palette uses a 344 px maximum width and 101 px tile width. Both use the shared 6 px palette gap and shared section-header style; keep their content-specific tile proportions while preserving the compact panel treatment.

Keep visual controls compact while preserving the 44 px hit area for small standalone actions. Use the same radius for controls and panels in every feature.

### Opacity

| Token | Value | Use |
|---|---:|---|
| Disabled | 0.48 | Disabled control content |
| Hover | 0.08 | Subtle hover tint |
| Focus | 0.12 | Focus and pressed emphasis |
| Subtle backdrop | 0.10 | Canvas scrim behind compact panels |
| Overlay | 0.52 | Dialog and modal scrim |
| Watermark | 0.54 | Secure-share preview stamp text |
| Paper texture highlight | 0.018; subtle 0.01 | Blueprint paper surface finish |
| Paper texture shade | 0.03; subtle 0.015 | Blueprint paper surface finish |

### Elevation

| Shadow role | Vertical offset | Blur |
|---|---:|---:|
| Panel | 2 px | 6 px |
| Control | 1 px | 3 px |
| Pressed control | 1 px | 2 px |
| Floating control | 4 px | 16 px |
| Ambient near | 1 px | 2 px |
| Ambient far | 6 px | 16 px |
| Primary action | 1 px | 2 px |
| Popover near | 4 px | 20 px |
| Popover far | 12 px | 32 px |

### Motion

Use shared `AppMotion` values: short 120 ms, hover 140 ms, standard 180 ms, snappy 220 ms, smooth 300 ms, panel settle 440 ms, and a 50 ms stagger step. Shared easing curves are snappy `cubic-bezier(0.175, 0.885, 0.32, 1.1)`, smooth `cubic-bezier(0.19, 1, 0.22, 1)`, settle `cubic-bezier(0.22, 0.9, 0.16, 1)`, and ease-in `cubic-bezier(0.55, 0.055, 0.675, 0.19)`. Respect `MediaQuery.disableAnimations`; animations must not shift nearby controls or interrupt canvas input.

## Component rules

| Component | Default treatment |
|---|---|
| Primary button | Theme accent fill, contrasting label, 30 px compact height, 8 px radius; keep keyboard focus visible |
| Secondary button | Transparent or softly tinted surface, primary text, 1 px panel border |
| Icon action | 16 px icon, compact visual bounds, descriptive tooltip/semantics, 44 px minimum hit target |
| Panel | No extra outer frame; 12 px radius, 1 px subtle border, 8 px internal spacing |
| Field | 36 px minimum height, 8 px horizontal inset, 8 px radius, theme-accent focus border |
| Switch / checkbox | Flutter Cupertino controls with semantic labels and theme colors on every supported platform |
| Progress indicator | Theme-accent circular indicator, 20 px size, and 3 px linear height for progress |
| Menu / popover | Anchored to its trigger, compact 4 px vertical inset, elevated panel surface, 12 px radius |
| Dialog | 16 px radius, restrained elevation, clear title and one primary action |
| Inspector section | Short section heading, 8–12 px between groups, 4–8 px between related controls |
| Status notice | 520 px maximum width; float clear of canvas toolbars and panel controls |

## Interaction and accessibility

- Use one consistent vector icon family and never use emoji as interface icons.
- Give icon-only actions a tooltip and semantic label. Expose selected, expanded, disabled, and locked states.
- Keep text contrast at 4.5:1 for normal text and make focus outlines visible against both panel and canvas surfaces.
- Preserve keyboard navigation and selection affordances. Do not rely on color alone to show lock, selection, or status.
- Use pressed and hover feedback without changing layout bounds. Honor reduced-motion settings.
- Let canvas and inspector content scroll within its own region; do not create large fixed gaps or hide controls behind overlays.

## Avoid

- Oversized padding, tall controls, and large blank bands between related tools.
- A separate card or frame around every inspector group.
- Unrelated accent colors, heavy gradients, large shadows, and excessive corner rounding.
- Hard-coded per-screen color, radius, type, or animation values when a shared token exists.
- Marketing-page patterns inside the editor workspace.
