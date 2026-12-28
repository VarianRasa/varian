# Cloudflare Pages

Cloudflare Pages serves the Flutter Web frontend. Supabase remains the app's
backend for authentication and cloud-synced project data; local storage remains
available for offline use.

## Projects and setup

The production web app uses the existing Pages Direct Upload projects
`varian` (canvas) and `plus-varian` (landing), both on branch `main`.

For GitHub Actions, add `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` as
repository secrets. The token needs Cloudflare Pages edit access for the
hosting account. The manual `Deploy` workflow builds once and publishes the
same release to both projects when `target` is `web` or `all`.

For local deployment, authenticate Wrangler with the hosting account and run
`powershell -ExecutionPolicy Bypass -File .\tool\deploy_cloudflare_pages.ps1`.
The script publishes to both existing projects by default. Use `-OnlyCanvas`
or `-OnlyLanding` to publish one project.

The app uses its current origin as the auth redirect URL. Before promoting the
Cloudflare URLs, set the Supabase Auth Site URL to `https://varian.pages.dev`,
add both `https://varian.pages.dev` and `https://plus-varian.pages.dev` to the
Auth Redirect URLs, and add both to hosted Edge Function `ALLOWED_ORIGINS`
settings. Keep these exact origins; do not replace them with a wildcard.

Direct Upload is used so deployment only needs the Flutter build and Wrangler;
no Git remote is required. Direct Upload projects cannot later be converted to
Git integration; automatic Git deployments require a separate Pages project.

## Predeploy release gates

The local deployment script checks Dart formatting, builds Flutter Web,
validates required boot assets, and checks Cloudflare Pages file-count and
per-file size limits before publishing. The GitHub `Deploy` workflow runs the
repository quality workflow before publishing. Keep production promotion as a
deliberate operator action and retain the previous Pages deployment for
rollback.
