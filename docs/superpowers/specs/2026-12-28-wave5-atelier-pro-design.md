# Wave 5 — Atelier Pro Design

**Date:** 2026-12-28
**Program:** Varian 6-Studio Maturity Roadmap ([2026-12-28-studio-maturity-roadmap.md](2026-12-28-studio-maturity-roadmap.md))
**Depends On:** Wave 0 (`DesignTokenSet`, `StudioHostDelegate`), Wave 1 (Team Components), Wave 3 (Motion `@keyframes`)
**Target Platforms:** Web + Windows Desktop Parity + Supabase Backend

---

## 1. Goals & Scope

Elevate `WorkspaceStudioMode.atelier` to Webflow + Framer + Stacki production maturity across four major pillars:

1. **Real CMS Collections, Dynamic Routing & Static Expansion:**
   - Wire `VarianCollection` (`lib/features/media/domain/content_collections.dart`) into a real `AtelierCmsRepository` backed by Supabase (`supabase/migrations/20261228150000_atelier_cms_forms_domains.sql`: `public.cms_collections`, `public.cms_items`) + offline/guest local fallback (`LocalStorageService`).
   - Support dynamic route patterns on `CanvasPage` (`collectionSlug`, `routePattern`, e.g. `/blog/:slug`) and CMS field bindings on `StackiSettingsAttributes` (`data-cms-collection`, `data-cms-field`).
   - Expand repeated Collection Lists and generate per-item dynamic pages inside `DevFrameworkCodegen.generateAtelierPageHtmlCss` + `AtelierSiteCompiler`, and add an Atelier CMS panel in `atelier_dock_panels.dart`.
2. **Multi-Page Static Site Compiler & One-Click Hosting:**
   - Implement `AtelierSiteCompiler` (`lib/features/canvas/domain/atelier_site_compiler.dart`) compiling all non-archived `CanvasPage`s + expanded CMS dynamic routes + localized routes + bundled assets from `DocumentAssetManifest` into `index.html`, `<slug>/index.html`, `404.html`, `sitemap.xml` (respecting `excludeFromSearch`), `robots.txt`, and `_redirects` packaged as a deployable ZIP (`package:archive`).
   - Add `AtelierHostingDeployService` (Cloudflare Pages Direct Upload & Vercel Deployments HTTP adapter using injectable client / secret refs, never committing secrets) + custom domain registry columns (`custom_domain`, `domain_verification_token`, `deploy_url`) on `project_publishing_destinations`.
3. **Forms Backend & Submissions Inbox:**
   - Add Supabase Edge Function `supabase/functions/form-submit/index.ts` (CORS, honeypot trap, per-IP/project rate limit, optional HMAC-SHA256 webhook forward) writing into `public.atelier_form_submissions` (strict RLS: `revoke all` from `anon`, service-role intake only, owner/member `SELECT`/`DELETE`).
   - Auto-wire `<form>` `action` endpoints in `generateAtelierPageHtmlCss` and add a **Forms Inbox** panel in `atelier_dock_panels.dart` backed by `AtelierFormsRepository`.
4. **Live In-App HTML Preview, Site Localization & Framer-Grade Scroll/Spring Runtime:**
   - Add live HTML preview bridge (`AtelierLivePreviewSheet` / `loadHtml` loopback server on Desktop + Blob/srcdoc iframe on Web) wired into `atelier_dock_panels.dart`.
   - Extend `CanvasPage` & `CanvasNode` metadata with per-locale copy/SEO overrides (`AtelierLocaleBundle`) emitting `/<locale>/<slug>/index.html` and `<link rel="alternate" hreflang="...">`.
   - Upgrade `_buildInteractionRuntimeMarkup` in `dev_framework_codegen.dart` with continuous scroll-progress parallax (`rAF` `[0..1]` scrubbing) and a real RK4 damped-spring JS solver honoring `prefers-reduced-motion`.

## 2. Verification Plan
- Unit, widget & contract tests for CMS repository/dynamic expansion, `AtelierSiteCompiler` multi-page bundle (`index.html`, `sitemap.xml`, `robots.txt`, `404.html`, `_redirects`, hreflang locales), hosting deploy adapter (injected mock HTTP client), SQL migration RLS contract (`cms_collections`, `cms_items`, `atelier_form_submissions`, custom domains), `form-submit` Edge Function contract, and continuous scroll-parallax / RK4 spring runtime output.
- Must pass `dart format`, `flutter analyze --no-pub`, and all Atelier, Publishing, and Codegen tests.
