import assert from 'node:assert/strict';
import test from 'node:test';

import { resolveLocalE2EBaseUrl } from './local_e2e_config.mjs';

test('uses the configured loopback port for the default app URL', () => {
  assert.equal(
    resolveLocalE2EBaseUrl({ baseUrl: undefined, port: '20131' }),
    'http://127.0.0.1:20131',
  );
});

test('canonicalizes an explicit loopback URL on the configured port', () => {
  assert.equal(
    resolveLocalE2EBaseUrl({
      baseUrl: 'http://localhost:20134/',
      port: '20134',
    }),
    'http://127.0.0.1:20134',
  );
});

test('rejects remote, credential-bearing, or mismatched app URLs', () => {
  for (const baseUrl of [
    'https://example.com:20131/',
    'http://203.0.113.7:20131/',
    'http://user:password@127.0.0.1:20131/',
    'http://127.0.0.1:20134/',
    'http://127.0.0.1:20131/project',
    'http://127.0.0.1:20131/?redirect=https://example.com',
  ]) {
    assert.throws(
      () => resolveLocalE2EBaseUrl({ baseUrl, port: '20131' }),
      /local loopback/,
      baseUrl,
    );
  }
});

test('rejects an invalid web port before constructing the app URL', () => {
  for (const port of ['0', '-1', '65536', '20131x']) {
    assert.throws(
      () => resolveLocalE2EBaseUrl({ baseUrl: undefined, port }),
      /valid TCP port/,
      port,
    );
  }
});
