---
version: 1
slug: "landing-presentation-landing-screen-dart-60a439fd"
primary_target: "lib/features/landing/presentation/landing_screen.dart"
related_targets: ["lib/app/theme.dart","lib/app/widgets/ui_primitives.dart","lib/main.dart"]
---

# Surface Brief — Varian Landing Page (Persuade, 3D kinetic blueprint theatre)

- **Scope:** Landing surface at `lib/features/landing/presentation/landing_screen.dart`, served at `/` on the plus Firebase site (`plus-varian.web.app`, detected by `lib/app/web_host.dart`) and at `/plus` on the apex host as a fallback alias. Related: `lib/app/theme.dart`, `lib/app/widgets/ui_primitives.dart`, `lib/features/canvas/presentation/guest_canvas_route_screen.dart` (workspace canvas at apex `/`; legacy `/studio` redirects there).
- **Visitor mode:** Persuade (first-time visitor decides and acts).
- **Audience & Task:** Creative practitioners arriving cold. They must understand what Varian is, see the real canvas working, configure it lightly, and enter the workspace in one action.
- **Action:** "Start creating" enters the real guest canvas at the apex root (existing `GuestCanvasRouteScreen`, unchanged); on the plus host it opens the apex origin in a new tab via `openWorkspaceCanvas`. Secondary actions: sign in (`/auth`), open Settings appearance (`/settings/appearance`).
- **Proof:** The real `CanvasScreen` editor embedded live and interactive as the dominant first-viewport stage (tilted 3D slab that settles flat on scroll), not a mockup, screenshot, or illustration. Visitor can pan, zoom, select, and edit/inspect real product objects.
- **Constraints:** Preserve Varian name/logo, guest-canvas behavior and promotion flow, GoRouter auth redirects, token rules (`context.appTokens`, no hardcoded hex in features), 44px hit targets, reduced-motion gating via `AppMotion.durationFor`. No invented commercial claims (no prices, customer counts, or benchmarks). Landing copy lives in the landing file with the same en/id switch so behavior is identical. `ValueKey` contract preserved: `landing-surface`, `landing-start-creating`, `landing-sign-in`, `landing-open-settings`, `landing-open-workspace`, `landing-configure-open/close`, `landing-live-canvas`, `landing-return-projects`, `landing-hero-start-creating`, `landing-footer-start-creating`, `landing-scroll-cue`.

## Direction contract

- **THESIS:** The landing stops being a split hero and becomes a kinetic 3D stage: a colossal outlined wordmark and the real workspace slab in perspective, unfolding flat as you scroll into the live canvas, refusing both the split-hero template and a flat screenshot card.
- **OWN-WORLD:** Varian blueprint token world (`AppTokens.fromShadcn`, Slate default, panel/control radii, hairlines, tabular mono readouts) carried as full material coverage: blueprint grid field behind everything, token-driven panels, Lucide iconography, Inter display type with tight tracking. The 3D is Flutter perspective transform on real widgets — no mockups, no copied logos/numbers from any reference site.
- **STORY:** A first-time visitor lands inside the blueprint field, feels the workspace slab staged in space, scrolls and the slab settles flat and playable, drags the real note, restyles the studio with the live theme dock, reads the offer, and enters the full workspace without leaving the surface.
- **FIRST VIEWPORT:** Full-bleed blueprint-grid stage; pinned top bar (logo, Features / Live canvas links, Appearance, Sign in, Start creating) overlaid outside the scroll view so it never scrolls away; colossal outlined VARIAN wordmark behind the slab (layered band on desktop, own band on compact); live `CanvasScreen` slab tilted in perspective, pointer-tracked on hover, entering inside the first viewport, with a viewport-pinned scroll cue at the fold that fades after `120px` of scroll. Primary action sits in the pinned top bar, always visible.
- **FORM:** `seed: none (pinned)` — "dibuat menjadi landing page 3d gitu atau kalo bisa dibuat agar menjadi seperti ini https://landonorris.com/ tetapi disesuaikan dengan projek" (user pinned the 3D, landonorris-energy direction in words; roll assignment kept as discipline, not as the world)
- **FINISH:** unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

## Unresolved

- Whether signed-in users should skip the landing and return to the project library. Default: landing at plus-host `/` (apex `/plus` alias); the existing back-to-canvas from Auth returns to `/`, which on the apex host now reopens the same guest draft directly. Workspace entry never loses the draft (autosave flush is owned by the root route's onExit). Owner-gated follow-up only if the `varian.app` registrar account is recovered: attach `plus.varian.app` as a custom domain and add its origin to the Supabase Auth redirect allowlist — see RELEASE_CHECKLIST.md. The static pre-boot shell that used to mask the plus host has been deleted; both hosts boot Flutter immediately.
