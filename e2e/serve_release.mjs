import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import process from 'node:process';
import { fileURLToPath } from 'node:url';

// Serves a production `flutter build web` output with correct MIME types and
// SPA fallback. Replaces `flutter run -d web-server`, whose dev server
// returns text/html for app_shell.js (the custom file in web/ is not a
// Flutter-managed asset), which headless Chromium then refuses to execute
// under strict MIME checking — Flutter never booted and the journey timed
// out waiting for the accessibility toggle. The release artifact also
// matches what actually ships to Firebase Hosting.

const e2eRoot = path.dirname(fileURLToPath(import.meta.url));
const repositoryRoot =
  process.env.VARIAN_REPOSITORY_ROOT ?? path.resolve(e2eRoot, '..');
const supabaseUrl = process.env.SUPABASE_URL ?? '';
const publishableKey = process.env.SUPABASE_PUBLISHABLE_KEY ?? '';
const webPort = Number(process.env.E2E_WEB_PORT ?? '20131');
const parsedUrl = new URL(supabaseUrl);
const loopbackHosts = new Set(['127.0.0.1', 'localhost', '::1']);

if (!loopbackHosts.has(parsedUrl.hostname) || parsedUrl.port !== '54331') {
  throw new Error('Browser E2E requires the repository local Supabase API.');
}
if (!publishableKey) {
  throw new Error('Local Supabase did not provide a publishable client key.');
}

function run(command, args, options = {}) {
  return new Promise((resolve) => {
    const child = spawn(command, args, {
      cwd: repositoryRoot,
      stdio: 'inherit',
      windowsHide: true,
      ...options,
    });
    child.on('error', () => resolve(1));
    child.on('close', (code) => resolve(code ?? 1));
  });
}

const buildDir = path.join(repositoryRoot, 'build', 'e2e-web');
const buildCode = await run(
  process.platform === 'win32' ? 'flutter.bat' : 'flutter',
  [
    'build',
    'web',
    '--release',
    '--no-wasm-dry-run',
    '--no-pub',
    '--output=build/e2e-web',
    `--dart-define=SUPABASE_URL=${supabaseUrl}`,
    `--dart-define=SUPABASE_PUBLISHABLE_KEY=${publishableKey}`,
  ],
  { shell: process.platform === 'win32' },
);
if (buildCode !== 0) {
  console.error(`flutter build web failed with exit code ${buildCode}`);
  process.exit(buildCode);
}

const mime = new Map([
  ['.html', 'text/html; charset=utf-8'],
  ['.js', 'text/javascript; charset=utf-8'],
  ['.mjs', 'text/javascript; charset=utf-8'],
  ['.json', 'application/json; charset=utf-8'],
  ['.wasm', 'application/wasm'],
  ['.css', 'text/css; charset=utf-8'],
  ['.png', 'image/png'],
  ['.svg', 'image/svg+xml'],
  ['.ico', 'image/x-icon'],
  ['.ttf', 'font/ttf'],
  ['.otf', 'font/otf'],
  ['.woff', 'font/woff'],
  ['.woff2', 'font/woff2'],
  ['.txt', 'text/plain; charset=utf-8'],
  // AssetManifest.bin / *.symbols fetched by Flutter must NOT be served as
  // application/octet-stream: Chromium treats top-level navigations to
  // octet-stream as downloads ("page.goto: Download is starting").
  ['.bin', 'application/x-ndjson'],
  ['.symbols', 'application/json'],
]);

async function readWithFallback(urlPath) {
  const normalized = path.normalize(urlPath).replace(/^(\.\.[/\\])+/, '');
  // SPA fallback must NOT serve index.html for asset-like paths (known
  // extension): a .js/.wasm/.bin request answered with HTML breaks module
  // loading silently and Flutter never boots. Only extensionless routes
  // (GoRouter paths) fall back to index.html.
  const hasKnownExtension = mime.has(path.extname(normalized).toLowerCase());
  try {
    return await readFile(path.join(buildDir, normalized));
  } catch {
    if (hasKnownExtension) return null;
    return readFile(path.join(buildDir, 'index.html'));
  }
}

const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url ?? '/', 'http://127.0.0.1');
    const pathname = decodeURIComponent(url.pathname);
    const body = await readWithFallback(pathname === '/' ? 'index.html' : pathname.slice(1));
    if (body === null) {
      res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('not found');
      return;
    }
    const ext = path.extname(pathname).toLowerCase();
    // Directory-like navigations (SPA routes) and the root document must be
    // served as HTML even though the URL has no extension; asset fetches use
    // their real extension. Keying the served type off the *resolved file*
    // instead of the URL avoids rendering index.html as plain text when a
    // route such as /auth falls back to it.
    const isSpaFallback = ext === '' || ext === '.html';
    res.writeHead(200, {
      'Content-Type': isSpaFallback
        ? 'text/html; charset=utf-8'
        : (mime.get(ext) ?? 'text/plain; charset=utf-8'),
      'Cache-Control': 'no-cache',
    });
    res.end(body);
  } catch (error) {
    res.writeHead(500, { 'Content-Type': 'text/plain' });
    res.end(String(error));
  }
});

await new Promise((resolve) => server.listen(webPort, '127.0.0.1', resolve));
console.log(`E2E release server listening on http://127.0.0.1:${webPort}`);

const stop = (signal) => {
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 2000).unref?.();
  process.kill(process.pid, signal);
};
process.on('SIGINT', () => stop('SIGINT'));
process.on('SIGTERM', () => stop('SIGTERM'));
