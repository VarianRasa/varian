# Varian Creative Studio: product research

**Prepared:** 2026-11-07  
**Scope:** Current first-party product capabilities and workflows for Figma, pen.dev (Pencil), Wonder, Affinity, Mobbin, and Canva; evidence-based product opportunities for Varian; and a documented dependency-advisory gate for the current worktree deployment script.

## Executive summary

Varian should not try to reproduce every screen and specialist tool from these products. The products occupy different parts of a creative workflow: collaborative interface design and prototyping (Figma), an agent-driven design/code canvas (pen.dev and Wonder), professional vector/photo/layout production (Affinity), product-interface reference research (Mobbin), and broad branded content production (Canva). [S1–S11]

**Recommended product direction:** one Creative Studio workspace with distinct but connected lanes for **Product Design**, **Design System**, **Research**, and **Brand Assets**. Make Varian’s own project files, reusable components/tokens, review history, and handoff the core. Treat external MCP servers and file formats as optional bridges, not evidence of an existing Varian integration. The cited vendor docs document vendor products and their own connection paths; they do not establish that Varian already connects to those services. [S1–S11]

**Dependency gate:** official Pub docs list no `dart pub audit` command. Pub does surface advisories during dependency resolution, but its docs ask developers to review and decide whether to upgrade, not to use that output as a fail-closed release gate. Google’s OSV-Scanner explicitly supports Dart `pubspec.lock`, documents CLI return codes, and provides a GitHub Action with `fail-on-vuln` enabled by default. It is a suitable replacement candidate, subject to pinning and validating it in the project’s actual CI/deploy path. [S12–S17]

## Product capability comparison

| Product | Verified first-party workflows | Varian opportunity and boundary |
| --- | --- | --- |
| **Figma** | Figma Design promotes multiplayer files, comments, cursor chat, vector tooling, components, variables, auto layout, branching, and prototyping/design-to-code workflows. Its MCP server can provide design context and write native content to Figma; writing outside drafts requires the remote server and a Full seat. [S1, S2] | Use as a benchmark for a real collaborative interface editor, design-system reuse, prototype review, and developer handoff. Figma MCP is a Figma-to-agent connection, not a Varian API integration. Confirm account, plan, permissions, and any product-specific API before promising direct sync. [S2] |
| **Pencil / pen.dev** | pen.dev supports an integrated agent or external MCP client connected to its running desktop/IDE host. Its docs describe `.pen` documents, a local stdio-to-app connection, Figma `.fig` import in the desktop app, image/SVG and webpage import, and PNG/JPEG/WEBP/PDF/SVG and HTML/CSS export. Imported webpages become visual layers and do not retain JavaScript interactions. [S3, S4] Its design/code workflow is iterative, not continuously synchronized by default. [S5] | Inspiration for an agent-assisted canvas and a practical import/export bridge. Test `.pen`/SVG/HTML handoff before choosing it as a Varian document format. Do not assume a hosted API: the documented MCP path requires pen.dev running with the target document open. [S3–S5] |
| **Wonder** | Wonder describes a canvas that can work with a product’s components, tokens, and source; it documents Figma-frame import, code on canvas, design tokens, graphics/effects, and AI-generated variations. [S6] Its hosted MCP can read and write Wonder canvas files through an authenticated account. Its docs list free-plan limits, including a weekly AI-generated-layer quota, Pro-only image/vector generation, and owner-only editing in Free workspaces. [S7] | Study its “design with the real code” loop and keep generated changes reviewable. Treat Wonder as an optional external MCP integration, not a component Varian can embed without a separate integration design, user authorization, plan review, and security review. [S6, S7] |
| **Affinity** | Affinity combines vector, pixel/photo, and page-layout workflows in one creative app. Its current product page lists importing PSD, AI, IDML, and DWG files with layers/structure preserved, non-destructive editing, and export to Canva for collaboration. [S8] | Inspiration for a separate brand-asset lane: illustrations, image treatment, logos, and print-ready layouts. Reproducing this depth inside Varian is a separate scope from a UI design canvas. The reviewed first-party page documents file workflows, not an API for Varian automation. [S8] |
| **Mobbin** | Mobbin markets a searchable library of shipped mobile/web screens and flows, with reference search and saved inspiration. Its MCP page describes AI-agent search/reference access and states MCP is available on Pro and Team plans. [S9, S10] | Build a Varian-owned research board: user-saved links/images, tags, notes, flow grouping, and explicit source attribution connected to design decisions. Do not mirror Mobbin’s catalogue; investigate licensing, API, retention, and permitted reuse before any ingest or display integration. The reviewed pages do not verify a public Varian-facing API or catalogue licence. [S9, S10] |
| **Canva** | Canva’s Visual Suite groups Docs, Sheets, Whiteboards, Presentations, Websites, Video, Print, Social, and other content workflows. Its page describes templates, brand controls, AI support, team collaboration, and product integrations; Affinity separately documents export into Canva. [S8, S11] | Treat campaign/content production as a later lane or export destination, not the core product-design editor. A direct Varian connector needs a specific supported API/app path and account permissions; general Canva integrations do not prove that a Varian connector exists. [S8, S11] |

## Recommended scope for Varian

These are **product opportunities**, not claims that these features already exist or that users have validated them. The comparison above suggests that a mature studio needs both a coherent editing core and clear handoffs among research, design, systems, assets, and implementation. [S1–S11]

### P0: Product-design foundation

- Project/file organization, pages, artboards/frames, responsive presets, layers, selection, text, vector primitives, image placement, alignment, and property inspection.
- Autosave with visible save/error state, undo/redo, named checkpoints, and restoreable versions. Keep changes recoverable before adding AI or external write operations.
- Design-system foundation: semantic color/type/spacing tokens, reusable components, variants, themes, and a documented source of truth. Keep tokens addressable in design and handoff workflows, following the reuse patterns evidenced by Figma, Pencil, and Wonder. [S1, S5, S6]
- Prototype links/interactions and review comments anchored to a frame or element. Include keyboard and accessibility states as first-class design content, not afterthoughts.

### P1: Research and handoff

- Reference boards with source URL, capture date, author/owner, notes, tags, and flow relationships. Start with user-authorized references and links; do not scrape or bulk-copy third-party libraries. Mobbin’s searchable screens and flows show the workflow value, while its plan-gated MCP shows a possible external route to research results. [S9, S10]
- Design review states: draft → ready for review → approved, with comments, resolved threads, and version comparisons.
- Handoff should export inspectable tokens, assets, responsive measurements, and a component/state inventory. Add code preview or code-linked iteration only after the app can preserve an explicit mapping from design objects to production components. Figma’s design context and Pencil/Wonder’s code-linked workflows show the category; Pencil documents that import does not itself create continuous synchronization. [S2, S5–S7]
- AI actions should create proposed variants, preserve originals, show a reviewable diff, and require explicit acceptance before overwriting a shared artifact. This borrows from the prompt/variation workflows documented by Figma and Wonder without assuming model quality or unrestricted writes. [S1, S6, S7]

### P2: Broader creative production

- Add a lightweight brand-asset workspace for vectors, image crops/adjustments, and export presets. Defer deep photo retouching, complex print prepress, and full desktop-publishing parity with Affinity. [S8]
- Add campaign/social/presentation templates only after core product-design and team-review workflows work. Canva is a useful benchmark for this broader output lane, not a reason to mix every output type into the design editor. [S11]

## Integration evidence and assumptions

| Service | Publicly documented connection surface | What remains unverified for Varian |
| --- | --- | --- |
| Figma | Remote and desktop MCP servers; agent workflows include reading design context and writing native canvas content. Write access has seat/permission constraints. [S2] | No Varian source-code connector review, OAuth flow, permission model, pricing validation, or end-to-end integration test was performed. |
| pen.dev | External MCP client connects to a running local desktop/IDE host with a `.pen` document open; documented file imports/exports include a subset of design and image formats. [S3, S4] | No evidence reviewed for a hosted Varian-to-Pencil API or continuous sync. |
| Wonder | Hosted MCP server with account authentication and read/write access to Wonder canvas files; documented plan quotas apply. [S7] | No evidence reviewed that Varian has a production connector or that a Varian user’s account/plan would authorize the intended workflow. |
| Mobbin | Vendor MCP for agent research, available on Pro and Team plans. [S10] | Public product pages reviewed do not establish a general API, image-reuse rights, or permission to store its catalogue in Varian. |
| Affinity | File-based creative workflows and named import/export compatibility; Affinity documents export to Canva. [S8] | No first-party automation/API for Varian was verified in the reviewed product page. |
| Canva | Broad suite, integrations, and Affinity-to-Canva export are documented. [S8, S11] | No specific Varian connector, API scope, or account authorization was verified. |

**Integration rule:** implement vendor connectors only after validating official API/MCP terms, user consent, per-user credentials, least-privilege read/write scopes, plan requirements, data retention, and failure/revocation behavior. Until then, ship standards-based exports and user-controlled imports. This is a security and product recommendation based on the different vendor connection boundaries above. [S2–S11]

## Dart dependency-advisory gate

### Evidence

- The official Dart `dart pub` reference lists supported subcommands such as `get`, `deps`, `outdated`, and `upgrade`, but does not list `audit`. As of this check, `dart pub audit` is therefore not a documented/supported core Pub command. The project guide documents Flutter **3.44.8** and Python **3.12** as its reproducible validation toolchain. [S12, R1]
- Pub’s official security-advisory guide says dependency resolution can surface advisories during `dart pub get`; it recommends reviewing the advisory and considering an upgrade when applicable. It does not document `dart pub get` as a fail-closed CI audit gate. [S13]
- OSV-Scanner’s supported-artifact table explicitly lists Dart `pubspec.lock` and `package_config.json`. Its source-scanning docs show `osv-scanner scan source --lockfile=...`; its output docs define exit code `0` for no vulnerability findings, `1` when vulnerabilities/findings exist, and `128` when no packages were found. [S14–S16]
- OSV-Scanner’s official GitHub Action docs state that `fail-on-vuln` defaults to `true`; they also describe a PR workflow that can fail on newly introduced vulnerabilities and a scheduled/full scan that fails when vulnerabilities are found. [S17]
- The current worktree-only `scripts/deploy-cloudflare-pages.ps1` unconditionally throws the `dart pub audit` message at lines 61–63. A read-only status check on `main` showed that script as untracked before this report was created; that is worktree evidence, not a committed or active release gate. [R2, R3]

### Recommendation

Replace the unconditional throw with an explicitly provisioned, pinned OSV-Scanner CLI gate against the intended Flutter lockfile. Verify `pubspec.lock` is the authoritative tracked lockfile before wiring the command, for example:

```powershell
Invoke-RequiredTool 'osv-scanner'
Invoke-Gate 'Dart dependency advisory scan' {
  osv-scanner scan source --lockfile=./pubspec.lock
}
```

`Invoke-Gate` already fails on a non-zero command exit, so this shape blocks known vulnerability findings and scan errors; ensure a missing lockfile or “no packages found” also fails closed. Pin the scanner to a reviewed release in the environment/CI rather than downloading an unpinned `latest` binary during deployment. If using GitHub Actions instead of the local script, use the official reusable workflow and explicitly retain `fail-on-vuln: true`. [S14–S17, R2, R4]

This checks known advisories represented in OSV data, not all security defects. Keep human triage for exploitability, false positives, and exceptions. If policy requires offline scanning, OSV-Scanner documents a local-database offline mode that does not send project or dependency information; assess database freshness and update process before relying on it. [S14–S16, S18]

## Validation and limits

- **Checked:** current official product/tool docs and official Dart/OSV documentation, accessed 2026-11-07; read `AGENTS.md:10` and `scripts/deploy-cloudflare-pages.ps1:12-31,61-63`; checked targeted Git status before creating this report. [R1–R4]
- **Not run:** `dart pub audit`, OSV-Scanner, builds, tests, CI, deployment, Supabase checks, or any authenticated/vendor integration. No secrets were read; no vendor account was signed into; no external writes or purchases were made.
- **Limitations:** vendor feature pages are first-party descriptions and may be plan-dependent or change; this is desk research, not user interviews, usability testing, legal review, pricing analysis, or a complete Varian source-code integration audit. Treat the roadmap and integration decisions as hypotheses for Product, UX, Design Systems, and Architecture review.

## Sources

All external sources below are official first-party product or maintainer documentation. Access date for every URL: **2026-11-07**.

| ID | Source |
| --- | --- |
| S1 | [Figma Design](https://www.figma.com/design/) |
| S2 | [Figma MCP Server: Developer Docs](https://developers.figma.com/docs/figma-mcp-server/) |
| S3 | [pen.dev AI Integration](https://docs.pencil.dev/getting-started/ai-integration) |
| S4 | [pen.dev Import & Export](https://docs.pencil.dev/core-concepts/import-and-export) |
| S5 | [pen.dev Design ↔ Code](https://docs.pencil.dev/design-and-code/design-to-code) |
| S6 | [Wonder: What is Wonder](https://wonder.design/docs/what-is-wonder) |
| S7 | [Wonder MCP](https://wonder.design/docs/mcp) |
| S8 | [Affinity](https://www.affinity.studio/) |
| S9 | [Mobbin](https://mobbin.com/) |
| S10 | [Mobbin MCP](https://mobbin.com/mcp) |
| S11 | [Canva Visual Suite](https://www.canva.com/visual-suite/) |
| S12 | [Dart: `dart pub`](https://dart.dev/tools/pub/cmd) |
| S13 | [Dart: Security advisories](https://dart.dev/tools/pub/security-advisories) |
| S14 | [OSV-Scanner: Supported artifacts and manifests](https://google.github.io/osv-scanner/supported-languages-and-lockfiles/) |
| S15 | [OSV-Scanner: Project source scanning](https://google.github.io/osv-scanner/usage/scan-source) |
| S16 | [OSV-Scanner: Output and return codes](https://google.github.io/osv-scanner/output/) |
| S17 | [OSV-Scanner: GitHub Action](https://google.github.io/osv-scanner/github-action/) |
| S18 | [OSV-Scanner: Offline mode](https://google.github.io/osv-scanner/usage/offline-mode/) |
| R1 | Repository guidance, `AGENTS.md:10` (toolchain requirement); read 2026-11-07. |
| R2 | Worktree script, `scripts/deploy-cloudflare-pages.ps1:61-63` (unconditional throw); read 2026-11-07. |
| R3 | Read-only targeted Git status, `git status --short --branch -- docs/creative-studio-research-2026-11-07.md scripts/deploy-cloudflare-pages.ps1`; run 2026-11-07 before report creation. |
| R4 | Worktree script, `scripts/deploy-cloudflare-pages.ps1:12-31` (non-zero gate and required-tool checks); read 2026-11-07. |
