# Security Model

Last reviewed: 2026-12-09 · Applies to: this directory and below

## System and Scope

Varian is an internet-facing collaborative creative canvas SaaS. Clients are Flutter web/desktop/mobile apps using a public publishable Supabase key; authorization must come from Supabase Auth, Postgres RLS/RPC contracts, Edge Function checks, and storage policies, never from client-side hiding. A local Python FastAPI 3D worker and Deno Edge Functions are separate trust boundaries. Covered: `lib/`, `supabase/migrations/`, `supabase/functions/`, `tool/ai_3d_worker/`, CI workflows, and build config. Test fixtures and demo providers are excluded unless a weakness reaches a production path.

## Threat Model and Trust Boundaries

Assets: user accounts and sessions, project/document/collaboration data, storage objects, realtime presence/comments, AI/provider credentials, worker bearer tokens and artifacts, release integrity.

Actors: unauthenticated internet caller; authenticated user in another project; lower-privilege project member; malicious project member submitting crafted canvas/import/file/link data; compromised client supplying untrusted identifiers, URLs, and payloads; local operator (trusted only on their own machine).

Attacker-controlled inputs include Auth/API request bodies and headers, realtime payloads, canvas node/edge JSON, imported files/documents, URLs and hostnames, storage object names, AI tool arguments, and worker job parameters. Boundaries: client to Supabase Auth/PostgREST/Storage/Realtime/Edge Functions; Edge Functions to third-party providers; app to local worker; CI runners to secrets and artifacts.

## Component Map

| Path | Purpose | Invariants |
| --- | --- | --- |
| `lib/features/auth/` | Supabase Auth entry points and session lifecycle | INV-1, INV-2, INV-3 |
| `lib/data/remote/` | Backend config, client bootstrap, service calls | INV-2, INV-6 |
| `supabase/migrations/` | Schema, RLS policies, RPC authorization | INV-1, INV-2, INV-4 |
| `supabase/functions/` | Deno Edge Functions and provider proxies | INV-1, INV-4, INV-5, INV-7 |
| `lib/features/collaboration/` | Realtime rooms, presence, comments, CRDT sync | INV-1, INV-2 |
| `lib/features/ai/` | AI tool dispatch, agent CLI bridge, provider calls | INV-1, INV-5, INV-7 |
| `lib/features/assets/` | Asset library, uploads, artifact stores | INV-1, INV-4 |
| `lib/features/import/` | File/document import parsing | INV-4, INV-8 |
| `tool/ai_3d_worker/` | Local FastAPI job and artifact service | INV-1, INV-5, INV-7 |
| `.github/workflows/` | CI jobs, secrets, artifact handling | INV-6, INV-9 |
| `pubspec.yaml` | Flutter dependency lock surface | INV-9 |
| `deno.lock` | Frozen Edge Function dependency lock | INV-9 |

## Security Invariants

- **INV-1** A caller may read or mutate only objects in projects they are authorized for. Enforced by: `supabase/migrations/`, `RLS`, `lib/data/remote/supabase_service.dart`.
- **INV-2** Missing, expired, or mismatched identity fails closed for protected reads and writes. Enforced by: `lib/features/auth/state/auth_provider.dart`, `lib/app/supabase_bootstrap.dart`, `supabase/migrations/`.
- **INV-3** Session and account transitions do not leak one account's local durable state to another. Enforced by: `lib/data/local/account_scoped_local_storage.dart`, `lib/features/auth/state/auth_provider.dart`.
- **INV-4** Untrusted files, URLs, and parsed documents are bounded and validated at ingestion. Enforced by: `lib/features/import/`, `lib/features/assets/`, `supabase/functions/`.
- **INV-5** Scoped tokens and provider credentials never widen beyond their intended audience, origin, or lifetime. Enforced by: `supabase/functions/`, `tool/ai_3d_worker/`, `lib/data/remote/backend_config.dart`.
- **INV-6** Secrets and service-role keys never ship in client code, logs, URLs, or committed fixtures. Enforced by: `lib/data/remote/supabase_app_config.dart`, `.github/workflows/quality.yml`.
- **INV-7** Rate limits and abuse controls gate expensive or bulk operations proportionate to exposure. Enforced by: `supabase/functions/`, `tool/ai_3d_worker/`, `lib/features/ai/`.
- **INV-8** Parsers bound size, depth, and count for untrusted structured input. Enforced by: `lib/features/import/`, `lib/domain/models/vector_path_payload.dart`, `lib/domain/models/node_payload.dart`.
- **INV-9** CI and dependencies remain pinned and reproducible; frozen checks are not bypassed. Enforced by: `deno.lock`, `pubspec.lock`, `.github/workflows/quality.yml`.

## Finding Classes

| Class | Invariant | Reportable | Severity context |
| --- | --- | --- | --- |
| Cross-project read/write or RPC authorization bypass | INV-1 | Yes | Critical if unauthenticated or cross-tenant; High if authenticated cross-project |
| Auth bypass, session fixation, or account-state leak | INV-2, INV-3 | Yes | Critical/High by reachability and data exposed |
| SQL/RPC injection, unsafe dynamic query construction | INV-4 | Yes | Critical/High when attacker input reaches sink |
| Stored/reflected/DOM XSS, unsafe HTML/SVG rendering | INV-4 | Yes | High for stored in shared docs; Medium for self-only |
| SSRF, open redirect, unsafe URL fetch | INV-4, INV-5 | Yes | High when server-side fetch to internal/metadata targets |
| Secret or service-role key exposure | INV-6 | Yes | Critical for live secrets; High for scoped tokens |
| Insecure file upload, path traversal, unsafe archive/export handling | INV-4, INV-8 | Yes | High/Critical by write location and execution reach |
| Missing rate limit on costly/abusable endpoints | INV-7 | Yes | Medium/High by cost and amplification |
| Dependency vulnerability in a shipped path | INV-9 | Yes | By vendor severity and exploitability in this app |
| Self-XSS only, test/demo-only weakness with no prod path | — | No | Owner-confirmed exclusion, 2026-12-09 |

## Out of Scope, Exclusions, and Accepted Risk

- Test-only and demo-provider weaknesses with no production path — excluded by owner decision 2026-12-09.
- Local-only mode explicitly designed to operate without a signed-in account must still not expose another account's durable state; any such leak remains reportable.
- Accepted risk: none recorded.

## Known Limitations and Compensating Controls

- Production Supabase configuration cannot be fully verified from this worktree alone; code, migrations, and local-stack behavior are evidence, live project settings remain a residual check.
- Client publishable keys are public by design and rely on RLS/RPC authorization.
