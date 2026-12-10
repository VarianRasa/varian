import assert from 'node:assert/strict';
import test from 'node:test';

import { isAllowedBrowserRequestUrl } from './local_browser_request_guard.mjs';

test('allows loopback browser requests and required Flutter static origins', () => {
  for (const url of [
    'http://127.0.0.1:20131/auth',
    'http://localhost:54331/auth/v1/signup',
    'http://[::1]:54331/rest/v1/projects',
    'https://cdn.jsdelivr.net/gh/Knightro63/flutter_angle/assets/gles_bindings.js',
    'https://www.gstatic.com/flutter-canvaskit/canvaskit.wasm',
    'https://fonts.gstatic.com/s/notosanssymbols/font.woff2',
  ]) {
    assert.equal(isAllowedBrowserRequestUrl(url), true, url);
  }
});

test('rejects production Supabase, unapproved remote origins, malformed, and non-HTTP requests', () => {
  for (const url of [
    'https://jnpxpylzzskaukgwhuzg.supabase.co/auth/v1/signup',
    'http://127.0.0.1.example.com:54331/auth/v1/signup',
    'http://203.0.113.7:54331/auth/v1/signup',
    'https://fonts.googleapis.com/css?family=Example',
    'not a URL',
    'file:///tmp/example',
  ]) {
    assert.equal(isAllowedBrowserRequestUrl(url), false, url);
  }
});
