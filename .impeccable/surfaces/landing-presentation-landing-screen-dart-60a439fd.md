---
version: 1
slug: "landing-presentation-landing-screen-dart-60a439fd"
primary_target: "lib/features/landing/presentation/landing_screen.dart"
related_targets: ["lib/app/theme.dart","lib/app/widgets/ui_primitives.dart","lib/main.dart"]
---

# Surface Brief — Varian Landing Page (Persuade, canvas-integrated)

- **Scope:** Landing surface at `lib/features/landing/presentation/landing_screen.dart`, served at `/` on the plus Firebase site (`plus-varian.web.app`, detected by `lib/app/web_host.dart`; any future `plus.*` custom domain also matches) and at `/plus` on the apex host as a fallback alias. Related: `lib/app/theme.dart`, `lib/app/widgets/ui_primitives.dart`, `lib/features/canvas/presentation/guest_canvas_route_screen.dart` (workspace canvas now at apex `/`; legacy `/studio` redirects there).
- **Visitor mode:** Persuade (first-time visitor decides and acts).
- **Audience & Task:** Creative practitioners arriving cold. They must understand what Varian is, see the real canvas working, configure it lightly, and enter the workspace in one action.
- **Action:** "Start creating" enters the real guest canvas at the apex root (existing `GuestCanvasRouteScreen`, unchanged); on the plus host it opens the apex origin in a new tab via `openWorkspaceCanvas`. Secondary actions: sign in (`/auth`), open Settings appearance (`/settings/appearance`).
- **Proof:** The real `CanvasScreen` editor embedded live and interactive in the first viewport — not a mockup, screenshot, or illustration. Visitor can pan, zoom, select, and add shapes on the actual product surface.
- **Constraints:** Preserve Varian name/logo, guest-canvas behavior and promotion flow (canvas now at apex `/`, `/studio` redirects there), GoRouter auth redirects, token rules (`context.appTokens`, no hardcoded hex in features), 44px hit targets, reduced-motion gating via `AppMotion.durationFor`. No invented commercial claims (no prices, customer counts, or benchmarks). Localization for en/id via `CreativeStudioLocalizations` keys is the target; if the bump is large, landing copy lives in the landing file with the same en/id switch so behavior is identical.

## Direction contract

- **THESIS:** The landing page IS the canvas: the first viewport opens directly onto the living Varian workspace with the offer set into its chrome, refusing the category-default split hero (headline left, product screenshot right, CTA below).
- **OWN-WORLD:** `shadcn_flutter` semantic tokens from `AppTokens.fromShadcn` (Slate default), hairline borders, flat surfaces, `controlRadius`/`panelRadius` geometry, `LucideIcons`, Inter type scale. Theme palette, mode, radius, and scaling are live-configurable from the landing itself through the same providers Settings uses.
- **STORY:** A first-time visitor lands, immediately works on the real canvas, optionally restyles the studio with the live theme controls, reads the one-line offer, and enters the full workspace without leaving the surface.
- **FIRST VIEWPORT:** Full-bleed live `CanvasScreen` filling the viewport; a floating top bar (logo, offer line, Start creating / Sign in) set into the canvas chrome; a floating theme-configuration dock at the bottom edge (palette swatches, radius, scaling) using the same `_AppearanceChoiceSurface` grammar as Settings. Primary action sits in the top bar, always visible.
- **FORM:** `seed: none (pinned)` — "desain style yang sangat interaktif dan mengikuti desain sistem projek app ini yaitu shadcn_flutter dan landing page ini diintegrasikan / dikonfigurasikan dengan canvas workspace app nya"
- **FINISH:** unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

## Unresolved

- Whether signed-in users should skip the landing and return to the project library. Default: landing at plus-host `/` (apex `/plus` alias); the existing back-to-canvas from Auth returns to `/`, which on the apex host now reopens the same guest draft directly. Workspace entry never loses the draft (autosave flush is owned by the root route's onExit). Owner-gated follow-up only if the `varian.app` registrar account is recovered: attach `plus.varian.app` as a custom domain and add its origin to the Supabase Auth redirect allowlist — see RELEASE_CHECKLIST.md. The static pre-boot shell that used to mask the plus host has been deleted; both hosts boot Flutter immediately.
