import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {
  sanitizeNavigationUrl,
  readChromeBookmarksFromProfile,
  startChromeBridgeServer,
} from './server.mjs';

async function run() {
  // 1. URL sanitizer
  assert.equal(
    sanitizeNavigationUrl('https://id.pinterest.com/'),
    'https://id.pinterest.com/',
  );
  assert.equal(sanitizeNavigationUrl('chrome://settings'), 'chrome://settings');
  assert.equal(
    sanitizeNavigationUrl('chrome://password-manager/passwords'),
    'chrome://password-manager/passwords',
  );
  assert.equal(sanitizeNavigationUrl('javascript:alert(1)'), null);
  assert.equal(sanitizeNavigationUrl('file:///C:/Windows/win.ini'), null);

  // 2. Chrome Bookmarks JSON reader
  const tmpProfile = fs.mkdtempSync(path.join(os.tmpdir(), 'varian-bm-'));
  fs.mkdirSync(path.join(tmpProfile, 'Default'), { recursive: true });
  fs.writeFileSync(
    path.join(tmpProfile, 'Default', 'Bookmarks'),
    JSON.stringify({
      roots: {
        bookmark_bar: {
          name: 'Bookmarks Bar',
          children: [
            { type: 'url', name: 'Pinterest', url: 'https://www.pinterest.com' },
            { type: 'url', name: 'Unsafe', url: 'javascript:void(0)' },
          ],
        },
      },
    }),
  );
  const bms = readChromeBookmarksFromProfile(tmpProfile);
  assert.equal(bms.length, 1);
  assert.equal(bms[0].title, 'Pinterest');
  assert.equal(bms[0].url, 'https://www.pinterest.com/');

  // 3. HTTP + WebSocket bridge smoke test (mock mode)
  const handle = await startChromeBridgeServer({
    port: 19339,
    profileDir: tmpProfile,
    skipChromeLaunch: true,
  });
  try {
    const health = await (await fetch('http://127.0.0.1:19339/health')).json();
    assert.equal(health.ok, true);

    const bmResp = await (await fetch('http://127.0.0.1:19339/bookmarks')).json();
    assert.equal(bmResp.bookmarks.length, 1);

    const ws = new WebSocket('ws://127.0.0.1:19339/session?url=https://example.com');
    const firstMsg = await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('WS timeout')), 4000);
      ws.addEventListener('message', (e) => {
        clearTimeout(timer);
        resolve(JSON.parse(String(e.data)));
      });
      ws.addEventListener('error', reject);
    });
    assert.equal(firstMsg.type, 'ready');
    const copyMsg = await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('copy WS timeout')), 4000);
      ws.addEventListener('message', (e) => {
        const msg = JSON.parse(String(e.data));
        if (msg.type === 'clipboard') {
          clearTimeout(timer);
          resolve(msg);
        }
      });
      ws.send(JSON.stringify({ type: 'copySelection' }));
    });
    assert.equal(copyMsg.text, 'Mock copied text');
    assert.equal(copyMsg.cut, false);

    const pasteMsg = await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('paste WS timeout')), 4000);
      ws.addEventListener('message', (e) => {
        const msg = JSON.parse(String(e.data));
        if (msg.type === 'pasted') {
          clearTimeout(timer);
          resolve(msg);
        }
      });
      ws.send(JSON.stringify({ type: 'paste', text: 'hello from PC' }));
    });
    assert.equal(pasteMsg.text, 'hello from PC');
    ws.close();
  } finally {
    await handle.close();
    fs.rmSync(tmpProfile, { recursive: true, force: true });
  }

  // 4. Token auth test (for public/Docker remote deployments, including /audio)
  const authedHandle = await startChromeBridgeServer({
    port: 19340,
    profileDir: tmpProfile,
    authToken: 'secret-token-123',
    skipChromeLaunch: true,
  });
  try {
    const unauth = await fetch('http://127.0.0.1:19340/health');
    assert.equal(unauth.status, 401);
    const unauthAudio = await fetch('http://127.0.0.1:19340/audio');
    assert.equal(unauthAudio.status, 401);
    const okAuth = await fetch('http://127.0.0.1:19340/health', {
      headers: { Authorization: 'Bearer secret-token-123' },
    });
    assert.equal(okAuth.status, 200);
    const okAudio = await fetch('http://127.0.0.1:19340/audio?token=secret-token-123');
    assert.equal(okAudio.status, 200);
    assert.equal(okAudio.headers.get('content-type'), 'audio/mpeg');
  } finally {
    await authedHandle.close();
  }

  console.log('chrome_browser_bridge tests passed!');
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
