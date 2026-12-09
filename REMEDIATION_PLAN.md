# Varian remediation plan

Baseline **ba5521bf** plus tracked working-tree changes · **2026-12-08**

The [audit report](AUDIT_REPORT.md) contains severity, evidence, impact and verification for each finding. This plan orders changes by release risk and dependency. Preserve route contracts, existing documents, visual styling and design tokens. Use narrow changes and synthetic data for verification.

| Order | Findings | Work | Acceptance criteria |
| --- | --- | --- | --- |
| 1 · Restore trustworthy checks | F01, F02, F27–F30, F34 | Restore Canvas coverage against supported entry points. Make the committed Deno dependency graph reproducible. Correct confirmed compact landing overflow within current design. | Pinned SDK analysis, both editor suites, locked Edge tests and compact route matrices pass in clean CI. Verify browser zoom from the shipped entry path. Triage the remaining full-suite failures by unique cause. |
| 2 · Protect persisted work | F03–F05 | Keep Canvas revisions monotonic, preserve causal queue ordering, and add attachment lifecycle reconciliation. | Reordered autosaves cannot replace newer content. Offline replicas converge with interleaved edits. Interrupted uploads and deletes can recover without manual database changes or weakened access rules. |
| 3 · Gate production paths | F06, F07, F19, F20, F31 | Fence worker attempts and make timeouts stop consuming freed capacity. Make the Cloudflare scan gate runnable. Build and test immutable release artifacts. Resolve distribution requirements for any native platforms included in scope. | Fake delayed jobs respect capacity. Cloudflare dry-run passes and scanner errors stop release. Web/Windows builds and disposable auth smoke checks pass. Signed artifacts pass checks for included native platforms. Worker image advisories are triaged against a deployed SBOM and fixed before an affected rollout. Meeting remains gated on its existing manual matrix. |
| 4 · Stabilize Notes and generation | F08–F13, F21, F22, F26 | Page and fence note materialization and sync. Make job lifecycle, billing and recovery idempotent. Correct checkpoint deduplication, Notes loading and AI history scope. | Targeted failure-boundary, project-switch and replay tests pass. Provider readiness and rollback are proven in staging. Billing rollout includes canonical ordering, endpoint inventory and provider sandbox evidence. |
| 5 · Verify public UI and harden loading | F14–F18, F32 | Give Canvas predictable semantic actions. Resolve who serves the public landing. Align demo persistence with intended behavior, validate caption reflow and pin the web asset. | Release-hosted root, Plus and callback flows work in a fresh profile. Keyboard and screen-reader traversal succeeds. 320/390 pixel high-scale layouts retain visible content and immutable assets load in a clean build. Record authenticated cold-load timings before changing bundle boundaries. |
| 6 · Close uncertainties and reduce maintenance cost | F23–F25, F33 | Add disposable policy and first-write tests, then settle policy hypotheses. Trim dead paths after restoring coverage and agree artifact retention before cleanup. | Role and policy matrix is documented and tested. Initial snapshots preserve ordering. Editor behavior and goldens stay stable. New local captures stay outside tracked source and redacted secret-scan matches are triaged. |

## Production promotion criteria

- Require passing static analysis, tests and shipping builds on the candidate revision. Review coverage by critical branch and subsystem in addition to the aggregate percentage.
- Verify clean and upgrade migration paths and authorization behavior in a disposable Supabase stack. Review exact SQL and function diffs before separately authorized deployment.
- Compare post-deployment migration versions, function configuration, and artifact provenance against the release record. Verify backup recovery, operational ownership, and rollback in staging.
- Enable billing, meeting and GPU provider functionality only after the applicable provider, platform, monitoring and recovery checks pass.





