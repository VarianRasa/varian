---
version: 1
slug: "landing-presentation-landing-screen-dart-60a439fd"
primary_target: "lib/features/landing/presentation/landing_screen.dart"
related_targets: ["lib/app/theme.dart","lib/app/widgets/ui_primitives.dart","lib/main.dart"]
---

# Surface Brief — Varian Landing Page (Persuade, canvas-integrated)

- **Scope:** New landing surface at `lib/features/landing/presentation/landing_screen.dart`, routed at `/` in `lib/main.dart`. Related: `lib/app/theme.dart`, `lib/app/widgets/ui_primitives.dart`, `lib/features/canvas/presentation/guest_canvas_route_screen.dart` (workspace at `/studio`).
- **Visitor mode:** Persuade (first-time visitor decides and acts).
- **Audience & Task:** Creative practitioners arriving cold. They must understand what Varian is, see the real canvas working, configure it lightly, and enter the workspace in one action.
- **Action:** "Start creating" enters the real guest canvas at `/studio` (existing `GuestCanvasRouteScreen`, unchanged). Secondary actions: sign in (`/auth`), open Settings appearance (`/settings/appearance`).
- **Proof:** The real `CanvasScreen` editor embedded live and interactive in the first viewport — not a mockup, screenshot, or illustration. Visitor can pan, zoom, select, and add shapes on the actual product surface.
- **Constraints:** Preserve Varian name/logo, `/studio` guest-canvas behavior and promotion flow, GoRouter auth redirects, token rules (`context.appTokens`, no hardcoded hex in features), 44px hit targets, reduced-motion gating via `AppMotion.durationFor`. No invented commercial claims (no prices, customer counts, or benchmarks). Localization for en/id via `CreativeStudioLocalizations` keys is the target; if the bump is large, landing copy lives in the landing file with the same en/id switch so behavior is identical.

## Direction contract

- **THESIS:** The landing page IS the canvas: the first viewport opens directly onto the living Varian workspace with the offer set into its chrome, refusing the category-default split hero (headline left, product screenshot right, CTA below).
- **OWN-WORLD:** `shadcn_flutter` semantic tokens from `AppTokens.fromShadcn` (Slate default), hairline borders, flat surfaces, `controlRadius`/`panelRadius` geometry, `LucideIcons`, Inter type scale. Theme palette, mode, radius, and scaling are live-configurable from the landing itself through the same providers Settings uses.
- **STORY:** A first-time visitor lands, immediately works on the real canvas, optionally restyles the studio with the live theme controls, reads the one-line offer, and enters the full workspace without leaving the surface.
- **FIRST VIEWPORT:** Full-bleed live `CanvasScreen` filling the viewport; a floating top bar (logo, offer line, Start creating / Sign in) set into the canvas chrome; a floating theme-configuration dock at the bottom edge (palette swatches, radius, scaling) using the same `_AppearanceChoiceSurface` grammar as Settings. Primary action sits in the top bar, always visible.
- **FORM:** `seed: none (pinned)` — "desain style yang sangat interaktif dan mengikuti desain sistem projek app ini yaitu shadcn_flutter dan landing page ini diintegrasikan / dikonfigurasikan dengan canvas workspace app nya"
- **FINISH:** unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

## Unresolved

- Whether signed-in users should skip the landing and return to the project library. Default for v1: landing always at `/`; the existing back-to-canvas from Auth returns to `/`, which now shows the landing whose canvas opens the same guest draft. Workspace entry never loses the draft (autosave flush is owned by the existing `/studio` onExit).
