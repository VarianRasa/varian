import { spawnSync } from 'node:child_process';
import path from 'node:path';
import process from 'node:process';
import { fileURLToPath } from 'node:url';

import { resolveLocalE2EBaseUrl } from './local_e2e_config.mjs';

const e2eRoot = path.dirname(fileURLToPath(import.meta.url));
const repositoryRoot = path.resolve(e2eRoot, '..');
const supabaseCommand = process.platform === 'win32' ? 'supabase.cmd' : 'supabase';
const shell = process.platform === 'win32';
let startedHere = false;

function run(command, args, options = {}) {
  return spawnSync(command, args, {
    cwd: repositoryRoot,
    encoding: 'utf8',
    shell,
    windowsHide: true,
    ...options,
  });
}

function localStatus() {
  const result = run(supabaseCommand, ['status', '--output', 'json']);
  if (result.status !== 0) return null;
  try {
    return JSON.parse(result.stdout);
  } catch {
    return null;
  }
}

function startLocalStack() {
  // Mailer confirmations are enabled via [auth.email] enable_confirmations
  // in supabase/config.toml so the local stack matches hosted behaviour
  // (mailer_autoconfirm=false) and the journey's Mailpit flow runs for real.
  const result = run(supabaseCommand, [
    'start',
    '-x',
    'studio,logflare,vector,edge-runtime',
  ]);
  if (result.error || result.status !== 0) {
    const partialStatus = localStatus();
    if (
      partialStatus?.API_URL === 'http://127.0.0.1:54331' &&
      partialStatus.PUBLISHABLE_KEY
    ) {
      startedHere = true;
    }
    throw new Error(`Local Supabase start failed with exit code ${result.status}.`);
  }
  startedHere = true;
}

function stopLocalStack() {
  if (!startedHere) return;
  const result = run(supabaseCommand, ['stop']);
  startedHere = false;
  if (result.error || result.status !== 0) {
    throw new Error(`Local Supabase cleanup failed with exit code ${result.status}.`);
  }
}

function main() {
  const webPort = process.env.E2E_WEB_PORT ?? '20131';
  const baseUrl = resolveLocalE2EBaseUrl({
    baseUrl: process.env.E2E_BASE_URL,
    port: webPort,
  });
  let status = localStatus();
  if (!status) {
    startLocalStack();
    status = localStatus();
  }
  if (!status) {
    throw new Error('Local Supabase did not report a healthy status.');
  }

  const apiUrl = status.API_URL;
  const parsedUrl = new URL(apiUrl ?? '');
  const loopbackHosts = new Set(['127.0.0.1', 'localhost', '::1']);
  if (!loopbackHosts.has(parsedUrl.hostname) || parsedUrl.port !== '54331') {
    throw new Error('Refusing to run browser E2E against a non-local Supabase URL.');
  }
  if (!status.PUBLISHABLE_KEY) {
    throw new Error('Local Supabase did not report a publishable client key.');
  }

  console.log(`Using local Supabase API at ${apiUrl}.`);
  const env = {
    ...process.env,
    SUPABASE_URL: apiUrl,
    SUPABASE_PUBLISHABLE_KEY: status.PUBLISHABLE_KEY,
    E2E_BASE_URL: baseUrl,
    E2E_WEB_PORT: webPort,
    VARIAN_REPOSITORY_ROOT: repositoryRoot,
  };
  const playwright = process.execPath;
  const cliPath = path.join(e2eRoot, 'node_modules', '@playwright', 'test', 'cli.js');
  const result = spawnSync(
    playwright,
    [cliPath, 'test', '--config=playwright.config.mjs'],
    { cwd: e2eRoot, env, stdio: 'inherit', windowsHide: true },
  );
  if (result.error) throw result.error;
  process.exitCode = result.status ?? 1;
}

try {
  main();
} catch (error) {
  console.error(error instanceof Error ? error.message : 'Browser E2E setup failed.');
  process.exitCode = 1;
} finally {
  try {
    stopLocalStack();
  } catch (error) {
    console.error(error instanceof Error ? error.message : 'Local cleanup failed.');
    process.exitCode = 1;
  }
}
