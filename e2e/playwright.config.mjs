import { defineConfig } from '@playwright/test';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { resolveLocalE2EBaseUrl } from './local_e2e_config.mjs';

const e2eRoot = path.dirname(fileURLToPath(import.meta.url));
const webPort = process.env.E2E_WEB_PORT ?? '20131';
const baseURL = resolveLocalE2EBaseUrl({
  baseUrl: process.env.E2E_BASE_URL,
  port: webPort,
});

export default defineConfig({
  testDir: './tests',
  testMatch: '**/*.spec.mjs',
  fullyParallel: false,
  workers: 1,
  retries: 0,
  timeout: 120_000,
  expect: { timeout: 15_000 },
  reporter: 'list',
  outputDir: './test-results',
  use: {
    baseURL,
    browserName: 'chromium',
    headless: true,
    screenshot: 'only-on-failure',
    trace: 'retain-on-failure',
    video: 'retain-on-failure',
  },
  webServer: {
    command: 'node serve_flutter.mjs',
    cwd: e2eRoot,
    url: `${baseURL}/auth`,
    reuseExistingServer: false,
    timeout: 180_000,
    env: {
      SUPABASE_URL: process.env.SUPABASE_URL ?? '',
      SUPABASE_PUBLISHABLE_KEY: process.env.SUPABASE_PUBLISHABLE_KEY ?? '',
      E2E_WEB_PORT: webPort,
    },
  },
});
