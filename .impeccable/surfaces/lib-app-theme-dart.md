---
version: 1
slug: "lib-app-theme-dart"
primary_target: "lib/app/theme.dart"
related_targets: ["lib/app/widgets/ui_primitives.dart","lib/features/settings/presentation/settings_screen.dart","lib/main.dart"]
---

# Surface Brief — Varian shadcn_flutter Design System Migration

- **Scope:** Full application design system & UI migration (`lib/app/theme.dart`, `lib/app/widgets/ui_primitives.dart`, `lib/main.dart`, `lib/features/settings/presentation/settings_screen.dart`, and all feature views/widgets/icons).
- **Visitor mode:** Operate (desktop-first collaborative creative canvas & workspace studio).
- **Audience & Task:** Creative practitioners switching between canvas editing, layers, inspectors, notes, meetings, and workspace settings.
- **Constraints:** Preserve Varian brand identity, logo, canvas engine, Riverpod state, GoRouter routes, localization, and accessibility runtime; remove `cupertino_ui` and `cupertino_icons` completely; adopt `shadcn_flutter` (`^0.0.53`) components, `ColorSchemes` / `LegacyColorSchemes`, radius/scaling tokens, and `LucideIcons`.

## Direction contract

- **THESIS:** Replace the legacy Cupertino-wrapped chrome with a unified, crisp `shadcn_flutter` Operate interface where neutral precision frames the canvas and theme customization lives natively in `shadcn_flutter` tokens; refuses generic iOS-on-desktop controls and nested-card clutter.
- **OWN-WORLD:** `shadcn_flutter` semantic color system (`ColorSchemes.lightSlate`/`darkSlate` default, plus Zinc, Neutral, Gray, Stone, Blue, Violet, Rose, Orange, Green), hairline `border`/`input` strokes, `muted`/`accent` hover states, configurable `radius` (`0.0`–`1.0`) and `scaling` (`0.9`–`1.1`), and uniform-stroke `LucideIcons`.
- **STORY:** Users immediately recognize a cohesive, modern desktop-first studio shell, adjust theme palette, light/dark/system mode, corner radius, and UI scaling directly in Settings with instant live feedback, and operate canvas tools without visual friction.
- **FIRST VIEWPORT:** Full-bleed workspace shell and Settings two-column layout (compact left sidebar navigation + clean border-separated content panels) with inline `shadcn_flutter` palette swatch grid, theme mode toggle, radius & scaling selectors, and live accessibility switches.
- **FORM:** `seed: none (pinned)` — "migrasi seluruh desain sistem dan interface pada projek ini agar menggunakan desain sistem dari depedency shadcn_flutter dan warna tema disesuai dengan apa yang ada di depedency shadcn_flutter ... semua cupertino_ui yang ada di projek ini di migrasi semuanya ke shadcn_flutter ... disesuaikan juga desain settingsnya bagaimana agar selaras dengan shadcn_flutter".
- **FINISH:** unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
