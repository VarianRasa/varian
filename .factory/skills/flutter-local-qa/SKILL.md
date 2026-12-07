---
name: flutter-local-qa
description: Run Varian's Flutter web app against local Supabase for authenticated interactive QA without using production credentials or weakening auth.
---

# Flutter local QA

Use this skill when an agent needs to exercise the real Flutter web app interactively.

## Safety requirements

- Run from the repository root on a machine with Flutter, Supabase CLI, Docker, and Chrome.
- Use only the local Supabase stack. Never use service-role keys, production accounts, or production backend URLs.
- Do not reset the local database. The launch script starts or reuses the local stack and rejects non-loopback API URLs.
- Do not add auth bypasses or credentials to source, command files, or logs.

## Run

1. Run `flutter pub get`.
2. Run `./tool/run_flutter_local_qa.ps1` in PowerShell. It starts local Supabase and serves Flutter at `http://127.0.0.1:20131` with the local publishable client key. Open that URL in an isolated Chrome profile.
3. In the app, select **Sign up** and create a disposable local email/password.
4. Open the local Mailpit inbox at `http://127.0.0.1:54333` and confirm the message.
5. Sign in and create a sample workspace/project to exercise an authenticated app flow.
6. Stop Flutter with Ctrl+C. When finished with local services, run `supabase stop` without `--no-backup` or reset options.

The local credentials and account remain confined to the local Supabase instance. The app still uses its normal Supabase Auth flow and database policies.
