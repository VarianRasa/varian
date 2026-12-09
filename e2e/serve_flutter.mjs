import { spawn } from 'node:child_process';
import process from 'node:process';

const supabaseUrl = process.env.SUPABASE_URL ?? '';
const publishableKey = process.env.SUPABASE_PUBLISHABLE_KEY ?? '';
const webPort = process.env.E2E_WEB_PORT ?? '20131';
const parsedUrl = new URL(supabaseUrl);
const loopbackHosts = new Set(['127.0.0.1', 'localhost', '::1']);

if (!loopbackHosts.has(parsedUrl.hostname) || parsedUrl.port !== '54331') {
  throw new Error('Browser E2E requires the repository local Supabase API.');
}
if (!publishableKey) {
  throw new Error('Local Supabase did not provide a publishable client key.');
}

const flutterCommand = process.platform === 'win32' ? 'flutter.bat' : 'flutter';
const child = spawn(
  flutterCommand,
  [
    'run',
    '--release',
    '--no-pub',
    '-d',
    'web-server',
    '--web-hostname=127.0.0.1',
    `--web-port=${webPort}`,
    `--dart-define=SUPABASE_URL=${supabaseUrl}`,
    `--dart-define=SUPABASE_PUBLISHABLE_KEY=${publishableKey}`,
  ],
  {
    cwd: process.env.VARIAN_REPOSITORY_ROOT,
    env: process.env,
    shell: process.platform === 'win32',
    stdio: 'inherit',
    windowsHide: true,
  },
);

const stop = (signal) => {
  if (!child.killed) child.kill(signal);
};
process.on('SIGINT', () => stop('SIGINT'));
process.on('SIGTERM', () => stop('SIGTERM'));
child.on('error', (error) => {
  console.error(`Could not start Flutter web: ${error.message}`);
  process.exitCode = 1;
});
child.on('exit', (code, signal) => {
  if (signal) process.kill(process.pid, signal);
  else process.exitCode = code ?? 1;
});
