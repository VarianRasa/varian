# Browser E2E

The browser suite uses Playwright against the repository's local Supabase stack and Flutter web server. It creates a unique disposable local email account and project, confirms signup through local Mailpit, renames the project, reloads it, and checks that the locally saved project remains available during and after an injected local REST outage.

Run from the repository root:

```powershell
npm ci --prefix e2e
npm run install:browser --prefix e2e
npm run test:e2e --prefix e2e
```

The runner starts Supabase only when no local stack is already running, uses only its loopback API URL and publishable key in the Flutter web process, and stops only a stack it started itself. It does not reset the local database or contact the linked production Supabase project. The local Supabase and Mailpit endpoints must use the ports in `supabase/config.toml`; the E2E web server uses `127.0.0.1:20131`.
