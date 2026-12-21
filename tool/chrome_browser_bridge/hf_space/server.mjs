#!/usr/bin/env node
/**
 * Varian Chrome-Based Browser Bridge (zero external npm dependencies).
 *
 * Launches a real Google Chrome / Microsoft Edge process with a persistent
 * user profile (`--user-data-dir`) and streams live interactive Chromium tabs
 * to Varian (both Flutter Web and Desktop) over local loopback HTTP + WebSocket
 * using the official Chrome DevTools Protocol (CDP).
 *
 * Security boundaries:
 * - Binds strictly to 127.0.0.1 by default.
 * - Uses a dedicated Varian Chrome profile directory; never reads the user's
 *   personal browser profile unless explicitly chosen via --profile-dir.
 * - Never strips X-Frame-Options/CSP or proxies credentials through a server.
 */

import http from 'node:http';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const WS_GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';

const ALLOWED_CHROME_PAGES = new Set([
  'chrome://settings',
  'chrome://settings/',
  'chrome://bookmarks',
  'chrome://bookmarks/',
  'chrome://downloads',
  'chrome://downloads/',
  'chrome://history',
  'chrome://history/',
  'chrome://password-manager',
  'chrome://password-manager/',
  'chrome://password-manager/passwords',
  'chrome://extensions',
  'chrome://extensions/',
  'chrome://version',
  'chrome://version/',
  'about:blank',
]);

export function sanitizeNavigationUrl(raw) {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;
  const lower = trimmed.toLowerCase();
  if (ALLOWED_CHROME_PAGES.has(lower)) return trimmed;
  if (lower.startsWith('chrome://settings/')) return trimmed;
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol === 'http:' || parsed.protocol === 'https:') {
      return parsed.toString();
    }
  } catch {
    return null;
  }
  return null;
}

export function findChromeBinary(explicitPath) {
  if (explicitPath && fs.existsSync(explicitPath)) return explicitPath;
  const candidates =
    process.platform === 'win32'
      ? [
          path.join(
            process.env['PROGRAMFILES'] || 'C:\\Program Files',
            'Google\\Chrome\\Application\\chrome.exe',
          ),
          path.join(
            process.env['PROGRAMFILES(X86)'] || 'C:\\Program Files (x86)',
            'Google\\Chrome\\Application\\chrome.exe',
          ),
          path.join(
            process.env['LOCALAPPDATA'] || '',
            'Google\\Chrome\\Application\\chrome.exe',
          ),
          path.join(
            process.env['PROGRAMFILES(X86)'] || 'C:\\Program Files (x86)',
            'Microsoft\\Edge\\Application\\msedge.exe',
          ),
          path.join(
            process.env['PROGRAMFILES'] || 'C:\\Program Files',
            'Microsoft\\Edge\\Application\\msedge.exe',
          ),
        ]
      : process.platform === 'darwin'
        ? [
            '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
            '/Applications/Chromium.app/Contents/MacOS/Chromium',
            '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
          ]
        : [
            '/usr/bin/google-chrome',
            '/usr/bin/google-chrome-stable',
            '/usr/bin/chromium',
            '/usr/bin/chromium-browser',
            '/usr/bin/microsoft-edge',
          ];
  for (const p of candidates) {
    if (p && fs.existsSync(p)) return p;
  }
  return null;
}

export function defaultProfileDir() {
  if (process.platform === 'win32') {
    const base = process.env['LOCALAPPDATA'] || os.homedir();
    return path.join(base, 'Varian', 'ChromeProfile');
  }
  return path.join(os.homedir(), '.config', 'varian-chrome-profile');
}

export function readChromeBookmarksFromProfile(profileDir) {
  const filePath = path.join(profileDir, 'Default', 'Bookmarks');
  if (!fs.existsSync(filePath)) return [];
  try {
    const raw = JSON.parse(fs.readFileSync(filePath, 'utf8'));
    const out = [];
    const visit = (node, folder) => {
      if (!node || typeof node !== 'object') return;
      if (node.type === 'url' && typeof node.url === 'string') {
        const safe = sanitizeNavigationUrl(node.url);
        if (safe) {
          out.push({
            title: String(node.name || safe),
            url: safe,
            folder,
          });
        }
      }
      if (Array.isArray(node.children)) {
        const nextFolder = node.name ? String(node.name) : folder;
        for (const child of node.children) visit(child, nextFolder);
      }
    };
    const roots = raw.roots || {};
    for (const key of Object.keys(roots)) {
      visit(roots[key], key);
    }
    return out;
  } catch {
    return [];
  }
}

/** Minimal RFC 6455 WebSocket server connection wrapper (zero dependencies). */
export class MinimalWsClient {
  constructor(socket) {
    this.socket = socket;
    this.closed = false;
    this.buffer = Buffer.alloc(0);
    this.listeners = { message: [], close: [] };

    socket.on('data', (chunk) => this._onData(chunk));
    socket.on('close', () => this._emitClose());
    socket.on('error', () => this._emitClose());
  }

  on(event, fn) {
    if (this.listeners[event]) this.listeners[event].push(fn);
  }

  sendJson(obj) {
    this.sendText(JSON.stringify(obj));
  }

  sendText(text) {
    if (this.closed || this.socket.destroyed) return;
    const payload = Buffer.from(text, 'utf8');
    const len = payload.length;
    let header;
    if (len < 126) {
      header = Buffer.alloc(2);
      header[0] = 0x81;
      header[1] = len;
    } else if (len < 65536) {
      header = Buffer.alloc(4);
      header[0] = 0x81;
      header[1] = 126;
      header.writeUInt16BE(len, 2);
    } else {
      header = Buffer.alloc(10);
      header[0] = 0x81;
      header[1] = 127;
      header.writeBigUInt64BE(BigInt(len), 2);
    }
    try {
      this.socket.write(Buffer.concat([header, payload]));
    } catch {
      this._emitClose();
    }
  }

  close() {
    if (this.closed) return;
    this.closed = true;
    try {
      this.socket.write(Buffer.from([0x88, 0x00]));
      this.socket.end();
    } catch {
      // ignore
    }
  }

  _emitClose() {
    if (this.closed) return;
    this.closed = true;
    for (const fn of this.listeners.close) {
      try {
        fn();
      } catch {
        // ignore
      }
    }
  }

  _onData(chunk) {
    this.buffer = Buffer.concat([this.buffer, chunk]);
    while (this.buffer.length >= 2) {
      const first = this.buffer[0];
      const second = this.buffer[1];
      const opcode = first & 0x0f;
      const masked = (second & 0x80) !== 0;
      let payloadLen = second & 0x7f;
      let offset = 2;

      if (payloadLen === 126) {
        if (this.buffer.length < 4) return;
        payloadLen = this.buffer.readUInt16BE(2);
        offset = 4;
      } else if (payloadLen === 127) {
        if (this.buffer.length < 10) return;
        payloadLen = Number(this.buffer.readBigUInt64BE(2));
        offset = 10;
      }

      const maskBytes = masked ? 4 : 0;
      if (this.buffer.length < offset + maskBytes + payloadLen) return;

      let payload = this.buffer.subarray(
        offset + maskBytes,
        offset + maskBytes + payloadLen,
      );
      if (masked) {
        const mask = this.buffer.subarray(offset, offset + 4);
        const unmasked = Buffer.alloc(payloadLen);
        for (let i = 0; i < payloadLen; i++) {
          unmasked[i] = payload[i] ^ mask[i & 3];
        }
        payload = unmasked;
      }
      this.buffer = this.buffer.subarray(offset + maskBytes + payloadLen);

      if (opcode === 0x8) {
        this.close();
        return;
      }
      if (opcode === 0x9) {
        // Pong
        const pongHeader = Buffer.from([0x8a, Math.min(125, payload.length)]);
        try {
          this.socket.write(
            Buffer.concat([pongHeader, payload.subarray(0, 125)]),
          );
        } catch {
          // ignore
        }
        continue;
      }
      if (opcode === 0x1) {
        const text = payload.toString('utf8');
        for (const fn of this.listeners.message) {
          try {
            fn(text);
          } catch {
            // ignore
          }
        }
      }
    }
  }
}

class CdpTabSession {
  constructor(wsClient, cdpWsUrl, initialSize) {
    this.client = wsClient;
    this.cdpWsUrl = cdpWsUrl;
    this.width = Math.max(240, Math.min(1920, initialSize.width || 960));
    this.height = Math.max(200, Math.min(1280, initialSize.height || 720));
    this.seq = 1;
    this.pending = new Map();
    this.cdp = null;
    this.currentUrl = '';
    this.currentTitle = '';
    this.closed = false;
    this.lastFrameAt = 0;
    this.lastFrameSentAt = 0;
    this.fallbackShotTimer = null;
  }

  async start() {
    this.cdp = new WebSocket(this.cdpWsUrl);
    await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('CDP connect timeout')), 8000);
      this.cdp.addEventListener('open', () => {
        clearTimeout(timer);
        resolve();
      });
      this.cdp.addEventListener('error', (err) => {
        clearTimeout(timer);
        reject(err);
      });
    });

    this.cdp.addEventListener('message', (evt) => {
      try {
        const msg = JSON.parse(String(evt.data));
        this._handleCdpMessage(msg);
      } catch {
        // ignore malformed frames
      }
    });
    this.cdp.addEventListener('close', () => this.dispose());

    await this.sendCdp('Page.enable');
    await this.sendCdp('Runtime.enable');
    // Present the real installed Chrome version cleanly without the
    // "HeadlessChrome/" token (which causes YouTube Live Chat and similar apps
    // to falsely display "older version of your browser").
    try {
      const ver = await this.sendCdp('Browser.getVersion');
      if (ver && typeof ver.userAgent === 'string' && ver.userAgent.includes('HeadlessChrome/')) {
        const cleanUa = ver.userAgent.replaceAll('HeadlessChrome/', 'Chrome/');
        await this.sendCdp('Emulation.setUserAgentOverride', {
          userAgent: cleanUa,
        });
      }
    } catch {
      // Optional if Browser.getVersion is unavailable.
    }
    try {
      const downloadsDir = path.join(os.homedir(), 'Downloads');
      fs.mkdirSync(downloadsDir, { recursive: true });
      await this.sendCdp('Browser.setDownloadBehavior', {
        behavior: 'allow',
        downloadPath: downloadsDir,
        eventsEnabled: true,
      });
    } catch {
      // Optional on older Chromium builds.
    }
    await this._applyViewport();
    await this._syncMeta();
    this._scheduleFallbackFrame(250);
  }

  _scheduleFallbackFrame(delayMs = 350) {
    if (this.closed) return;
    if (this.fallbackShotTimer) clearTimeout(this.fallbackShotTimer);
    const requestedAt = Date.now();
    this.fallbackShotTimer = setTimeout(async () => {
      if (this.closed || this.lastFrameAt >= requestedAt) return;
      try {
        const shot = await this.sendCdp('Page.captureScreenshot', {
          format: 'jpeg',
          quality: 76,
        });
        if (shot?.data && !this.closed) {
          this.lastFrameAt = Date.now();
          this.client.sendJson({
            type: 'frame',
            data: shot.data,
            width: this.width,
            height: this.height,
          });
        }
      } catch {
        // Ignore transient navigation screenshot failures.
      }
    }, delayMs);
  }

  sendCdp(method, params = {}) {
    if (!this.cdp || this.cdp.readyState !== WebSocket.OPEN) {
      return Promise.reject(new Error('CDP socket not open'));
    }
    const id = this.seq++;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error(`CDP timeout: ${method}`));
      }, 10000);
      this.pending.set(id, { resolve, reject, timer });
      this.cdp.send(JSON.stringify({ id, method, params }));
    });
  }

  async _applyViewport() {
    await this.sendCdp('Emulation.setDeviceMetricsOverride', {
      width: this.width,
      height: this.height,
      deviceScaleFactor: 1,
      mobile: false,
    });
    try {
      await this.sendCdp('Page.stopScreencast');
    } catch {
      // ignore if not started
    }
    await this.sendCdp('Page.startScreencast', {
      format: 'jpeg',
      quality: 60,
      maxWidth: this.width,
      maxHeight: this.height,
      everyNthFrame: 2,
    });
  }

  async _syncMeta() {
    try {
      const nav = await this.sendCdp('Page.getNavigationHistory');
      const idx = nav?.currentIndex ?? 0;
      const entries = nav?.entries || [];
      const cur = entries[idx];
      if (cur) {
        this.currentUrl = cur.url || this.currentUrl;
        this.currentTitle = cur.title || this.currentTitle;
        this.client.sendJson({
          type: 'meta',
          url: this.currentUrl,
          title: this.currentTitle,
          canGoBack: idx > 0,
          canGoForward: idx < entries.length - 1,
        });
      }
    } catch {
      // ignore
    }
  }

  _handleCdpMessage(msg) {
    if (msg.id && this.pending.has(msg.id)) {
      const entry = this.pending.get(msg.id);
      this.pending.delete(msg.id);
      clearTimeout(entry.timer);
      if (msg.error) entry.reject(new Error(msg.error.message || 'CDP error'));
      else entry.resolve(msg.result);
      return;
    }

    if (msg.method === 'Page.screencastFrame' && msg.params) {
      const { data, sessionId, metadata } = msg.params;
      const now = Date.now();
      this.lastFrameAt = now;
      this.sendCdp('Page.screencastFrameAck', { sessionId }).catch(() => {});
      // Backpressure & rate cap (~30 FPS): drop stale frames rather than
      // building up a multi-second video queue behind live audio.
      if (
        this.client.socket.writableLength > 192 * 1024 ||
        now - this.lastFrameSentAt < 33
      ) {
        return;
      }
      this.lastFrameSentAt = now;
      this.client.sendJson({
        type: 'frame',
        data,
        width: metadata?.deviceWidth || this.width,
        height: metadata?.deviceHeight || this.height,
      });
      return;
    }

    if (
      msg.method === 'Page.frameNavigated' ||
      msg.method === 'Page.navigatedWithinDocument' ||
      msg.method === 'Page.loadEventFired' ||
      msg.method === 'Page.frameStoppedLoading'
    ) {
      this._syncMeta();
      this._scheduleFallbackFrame(300);
    }
  }

  async handleClientCommand(cmd) {
    if (!cmd || typeof cmd !== 'object') return;
    switch (cmd.type) {
      case 'navigate': {
        const safe = sanitizeNavigationUrl(cmd.url);
        if (!safe) {
          this.client.sendJson({
            type: 'error',
            message: 'Blocked unsupported URL scheme.',
          });
          return;
        }
        await this.sendCdp('Page.navigate', { url: safe });
        await this._syncMeta();
        this._scheduleFallbackFrame(350);
        break;
      }
      case 'back': {
        const nav = await this.sendCdp('Page.getNavigationHistory');
        if (nav && nav.currentIndex > 0) {
          const target = nav.entries[nav.currentIndex - 1];
          await this.sendCdp('Page.navigateToHistoryEntry', {
            entryId: target.id,
          });
          await this._syncMeta();
        }
        break;
      }
      case 'forward': {
        const nav = await this.sendCdp('Page.getNavigationHistory');
        if (nav && nav.currentIndex < nav.entries.length - 1) {
          const target = nav.entries[nav.currentIndex + 1];
          await this.sendCdp('Page.navigateToHistoryEntry', {
            entryId: target.id,
          });
          await this._syncMeta();
        }
        break;
      }
      case 'reload':
        await this.sendCdp('Page.reload');
        break;
      case 'stop':
        await this.sendCdp('Page.stopLoading');
        break;
      case 'resize': {
        const w = Math.round(Number(cmd.width) || this.width);
        const h = Math.round(Number(cmd.height) || this.height);
        const nw = Math.max(240, Math.min(1920, w));
        const nh = Math.max(200, Math.min(1280, h));
        if (nw !== this.width || nh !== this.height) {
          this.width = nw;
          this.height = nh;
          await this._applyViewport();
          this._scheduleFallbackFrame(220);
        }
        break;
      }
      case 'mouse': {
        const eventType = String(cmd.eventType || 'mouseMoved');
        const params = {
          type: eventType,
          x: Number(cmd.x) || 0,
          y: Number(cmd.y) || 0,
          button: String(cmd.button || 'left'),
          buttons: Number(cmd.buttons) || 0,
          clickCount: Number(cmd.clickCount) || 1,
        };
        if (eventType === 'mouseWheel') {
          params.deltaX = Number(cmd.deltaX) || 0;
          params.deltaY = Number(cmd.deltaY) || 0;
        }
        await this.sendCdp('Input.dispatchMouseEvent', params);
        if (eventType === 'mouseReleased' || eventType === 'mouseWheel') {
          this._scheduleFallbackFrame(220);
        }
        break;
      }
      case 'key': {
        if (cmd.eventType === 'insertText' && typeof cmd.text === 'string') {
          await this.sendCdp('Input.insertText', { text: cmd.text });
        } else {
          await this.sendCdp('Input.dispatchKeyEvent', {
            type: String(cmd.eventType || 'keyDown'),
            key: String(cmd.key || ''),
            code: String(cmd.code || ''),
            text: typeof cmd.text === 'string' ? cmd.text : undefined,
            windowsVirtualKeyCode: Number(cmd.keyCode) || 0,
            modifiers: Number(cmd.modifiers) || 0,
          });
        }
        this._scheduleFallbackFrame(220);
        break;
      }
      case 'copySelection': {
        const shouldCut = Boolean(cmd.cut);
        const res = await this.sendCdp('Runtime.evaluate', {
          returnByValue: true,
          expression: `(function(){
            var el = document.activeElement;
            var text = '';
            if (el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA') && typeof el.selectionStart === 'number') {
              var s = el.selectionStart, e = el.selectionEnd;
              if (e > s) {
                text = String(el.value || '').slice(s, e);
                if (${shouldCut ? 'true' : 'false'}) {
                  if (typeof el.setRangeText === 'function') {
                    el.setRangeText('', s, e, 'start');
                  } else {
                    el.value = el.value.slice(0, s) + el.value.slice(e);
                  }
                  el.dispatchEvent(new Event('input', { bubbles: true }));
                }
              }
              return text;
            }
            var sel = window.getSelection ? window.getSelection() : null;
            if (sel) {
              text = sel.toString();
              if (${shouldCut ? 'true' : 'false'} && text && el && el.isContentEditable) {
                document.execCommand('delete');
              }
            }
            return text || '';
          })()`,
        });
        const text = typeof res?.result?.value === 'string' ? res.result.value : '';
        this.client.sendJson({ type: 'clipboard', text, cut: shouldCut });
        if (shouldCut) this._scheduleFallbackFrame(180);
        break;
      }
      case 'paste': {
        const text = typeof cmd.text === 'string' ? cmd.text : '';
        if (text) {
          await this.sendCdp('Input.insertText', { text });
          this._scheduleFallbackFrame(180);
        }
        break;
      }
      case 'selectAll': {
        await this.sendCdp('Runtime.evaluate', {
          returnByValue: true,
          expression: `(function(){
            var el = document.activeElement;
            if (el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA') && typeof el.select === 'function') {
              el.select();
              return true;
            }
            try { document.execCommand('selectAll'); return true; } catch (_) { return false; }
          })()`,
        });
        break;
      }
      case 'grabImages': {
        const res = await this.sendCdp('Runtime.evaluate', {
          returnByValue: true,
          expression: `(function(){
            var out = [], seen = {};
            var imgs = document.querySelectorAll('img');
            for (var i = 0; i < imgs.length && out.length < 24; i++) {
              var el = imgs[i];
              var src = el.currentSrc || el.src || '';
              if (!src || src.indexOf('http') !== 0) continue;
              if (el.naturalWidth > 0 && el.naturalWidth < 100) continue;
              if (el.naturalHeight > 0 && el.naturalHeight < 100) continue;
              if (seen[src]) continue;
              seen[src] = true;
              out.push(src);
            }
            return out;
          })()`,
        });
        const urls = Array.isArray(res?.result?.value) ? res.result.value : [];
        this.client.sendJson({ type: 'images', urls });
        break;
      }
      case 'screenshot': {
        const params = { format: 'png' };
        let outW = this.width;
        let outH = this.height;
        if (cmd.clip && typeof cmd.clip === 'object') {
          const cx = Math.max(0, Number(cmd.clip.x) || 0);
          const cy = Math.max(0, Number(cmd.clip.y) || 0);
          const cw = Math.max(16, Math.min(this.width, Number(cmd.clip.width) || this.width));
          const ch = Math.max(16, Math.min(this.height, Number(cmd.clip.height) || this.height));
          params.clip = { x: cx, y: cy, width: cw, height: ch, scale: 1 };
          outW = Math.round(cw);
          outH = Math.round(ch);
        }
        const shot = await this.sendCdp('Page.captureScreenshot', params);
        if (shot?.data) {
          this.client.sendJson({
            type: 'screenshot',
            data: shot.data,
            width: outW,
            height: outH,
            url: this.currentUrl,
            title: this.currentTitle,
          });
        }
        break;
      }
      case 'fullScreenshot': {
        const metrics = await this.sendCdp('Page.getLayoutMetrics');
        const contentSize = metrics?.cssContentSize || metrics?.contentSize || {};
        const fullW = Math.max(
          this.width,
          Math.min(4096, Math.ceil(Number(contentSize.width) || this.width)),
        );
        const fullH = Math.max(
          this.height,
          Math.min(16384, Math.ceil(Number(contentSize.height) || this.height)),
        );
        const shot = await this.sendCdp('Page.captureScreenshot', {
          format: 'png',
          captureBeyondViewport: true,
          clip: { x: 0, y: 0, width: fullW, height: fullH, scale: 1 },
        });
        if (shot?.data) {
          this.client.sendJson({
            type: 'screenshot',
            fullPage: true,
            data: shot.data,
            width: fullW,
            height: fullH,
            url: this.currentUrl,
            title: this.currentTitle,
          });
        }
        break;
      }
    }
  }

  dispose() {
    if (this.closed) return;
    this.closed = true;
    if (this.fallbackShotTimer) {
      clearTimeout(this.fallbackShotTimer);
      this.fallbackShotTimer = null;
    }
    for (const [, p] of this.pending) {
      clearTimeout(p.timer);
      p.reject(new Error('Session closed'));
    }
    this.pending.clear();
    if (this.cdp && this.cdp.readyState === WebSocket.OPEN) {
      try {
        this.cdp.close();
      } catch {
        // ignore
      }
    }
    this.client.close();
  }
}

export async function startChromeBridgeServer(options = {}) {
  const host = options.host || process.env.HOST || '127.0.0.1';
  const port = Number(options.port || process.env.PORT || 9333);
  const cdpPort = Number(options.cdpPort || process.env.CDP_PORT || 9222);
  const profileDir =
    options.profileDir || process.env.PROFILE_DIR || defaultProfileDir();
  const authToken = String(options.authToken ?? process.env.BRIDGE_TOKEN ?? '').trim();
  const visible = Boolean(options.visible);
  const skipChromeLaunch = Boolean(options.skipChromeLaunch);
  let chromeProc = null;

  function isAuthorized(req, parsedUrl) {
    if (!authToken) return true;
    const header = String(req?.headers?.authorization || '');
    const bearer = header.startsWith('Bearer ') ? header.slice(7).trim() : '';
    const queryToken = parsedUrl?.searchParams?.get('token') || '';
    return bearer === authToken || queryToken === authToken;
  }

  async function cdpFetch(endpoint, method = 'GET') {
    const resp = await fetch(`http://127.0.0.1:${cdpPort}${endpoint}`, {
      method,
    });
    if (!resp.ok) throw new Error(`CDP HTTP ${resp.status}`);
    const text = await resp.text();
    try {
      return JSON.parse(text);
    } catch {
      return text;
    }
  }

  async function ensureChromeRunning() {
    if (skipChromeLaunch) return { Browser: 'MockChrome/1.0' };
    try {
      return await cdpFetch('/json/version');
    } catch {
      // Launch Chrome with persistent profile
    }
    const bin = findChromeBinary(options.chromePath);
    if (!bin) {
      throw new Error(
        'Google Chrome or Microsoft Edge was not found. Pass --chrome-path <path>.',
      );
    }
    fs.mkdirSync(profileDir, { recursive: true });
    const isContainerLinux = process.platform === 'linux';
    const args = [
      `--remote-debugging-port=${cdpPort}`,
      `--user-data-dir=${profileDir}`,
      '--no-first-run',
      '--no-default-browser-check',
      '--autoplay-policy=no-user-gesture-required',
      '--window-size=1280,840',
      ...(isContainerLinux
        ? ['--no-sandbox', '--disable-dev-shm-usage', '--disable-gpu']
        : []),
      ...(visible ? [] : ['--headless=new']),
      'https://www.google.com',
    ];
    chromeProc = spawn(bin, args, {
      stdio: 'ignore',
      detached: false,
      env: process.env,
    });
    for (let i = 0; i < 40; i++) {
      await new Promise((r) => setTimeout(r, 250));
      try {
        return await cdpFetch('/json/version');
      } catch {
        // wait until CDP port accepts connections
      }
    }
    throw new Error(`Chrome started but CDP port ${cdpPort} did not respond.`);
  }

  let versionInfo = await ensureChromeRunning();

  function setCors(res, req) {
    const origin = req?.headers?.origin;
    res.setHeader('Access-Control-Allow-Origin', origin || '*');
    res.setHeader('Vary', 'Origin');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.setHeader('Access-Control-Allow-Private-Network', 'true');
  }

  function sendJson(res, status, data, req) {
    setCors(res, req);
    res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify(data));
  }

  function readBody(req) {
    return new Promise((resolve) => {
      let body = '';
      req.on('data', (c) => {
        body += c;
        if (body.length > 65536) req.destroy();
      });
      req.on('end', () => {
        try {
          resolve(body ? JSON.parse(body) : {});
        } catch {
          resolve({});
        }
      });
    });
  }

  const server = http.createServer(async (req, res) => {
    setCors(res, req);
    if (req.method === 'OPTIONS') {
      res.writeHead(204);
      res.end();
      return;
    }
    const parsed = new URL(req.url || '/', `http://${host}:${port}`);
    // Unauthenticated liveness probe for Hugging Face Spaces / Docker hosts
    // (exposes zero Chrome data, tabs, bookmarks, or profile paths).
    if (
      (parsed.pathname === '/' || parsed.pathname === '/healthz') &&
      req.method === 'GET'
    ) {
      return sendJson(
        res,
        200,
        { ok: true, service: 'varian-chrome-engine', authRequired: Boolean(authToken) },
        req,
      );
    }
    if (!isAuthorized(req, parsed)) {
      return sendJson(res, 401, { error: 'Unauthorized: invalid BRIDGE_TOKEN.' }, req);
    }
    try {
      if (parsed.pathname === '/health' && req.method === 'GET') {
        if (!skipChromeLaunch) {
          try {
            versionInfo = await cdpFetch('/json/version');
          } catch {
            versionInfo = await ensureChromeRunning();
          }
        }
        return sendJson(
          res,
          200,
          {
            ok: true,
            engine: versionInfo?.Browser || 'Chromium',
            profileDir,
            cdpPort,
            wsBase: `ws://${host}:${port}`,
            audioAvailable: process.platform === 'linux',
          },
          req,
        );
      }

      if (parsed.pathname === '/audio' && req.method === 'GET') {
        if (skipChromeLaunch) {
          res.writeHead(200, {
            'Content-Type': 'audio/mpeg',
            'Cache-Control': 'no-store, no-transform',
          });
          res.end();
          return;
        }
        if (process.platform !== 'linux') {
          return sendJson(
            res,
            501,
            { error: 'Container audio streaming is only needed on Linux Docker engines.' },
            req,
          );
        }
        const sinkName = process.env.PULSE_SINK || 'varian_sink';
        const ff = spawn(
          'ffmpeg',
          [
            '-loglevel', 'error',
            '-fflags', 'nobuffer',
            '-flags', 'low_delay',
            '-analyzeduration', '0',
            '-probesize', '32',
            '-thread_queue_size', '16',
            '-f', 'pulse',
            '-fragment_size', '512',
            '-i', `${sinkName}.monitor`,
            '-ac', '2',
            '-ar', '44100',
            '-codec:a', 'libmp3lame',
            '-b:a', '96k',
            '-reservoir', '0',
            '-write_xing', '0',
            '-id3v2_version', '0',
            '-flush_packets', '1',
            '-f', 'mp3',
            'pipe:1',
          ],
          {
            stdio: ['ignore', 'pipe', 'pipe'],
            env: { ...process.env, PULSE_LATENCY_MSEC: '25' },
          },
        );
        let headersSent = false;
        const stopFf = () => {
          if (!ff.killed) {
            try {
              ff.kill('SIGTERM');
            } catch {
              // ignore
            }
          }
        };
        ff.stderr.on('data', (chunk) => {
          const line = String(chunk).trim();
          if (line) console.error('[Varian Audio]', line);
        });
        ff.on('error', (err) => {
          if (!headersSent && !res.headersSent) {
            sendJson(res, 500, { error: `Audio encoder failed: ${err.message}` }, req);
          } else {
            try { res.end(); } catch {}
          }
        });
        headersSent = true;
        res.writeHead(200, {
          'Content-Type': 'audio/mpeg',
          'Cache-Control': 'no-store, no-transform',
          'Connection': 'keep-alive',
          'X-Content-Type-Options': 'nosniff',
        });
        res.flushHeaders();
        ff.stdout.pipe(res);
        req.on('close', stopFf);
        res.on('close', stopFf);
        return;
      }

      if (parsed.pathname === '/tabs' && req.method === 'GET') {
        if (skipChromeLaunch) return sendJson(res, 200, { tabs: [] }, req);
        const list = await cdpFetch('/json/list');
        const pages = (Array.isArray(list) ? list : [])
          .filter((t) => t.type === 'page')
          .map((t) => ({ id: t.id, title: t.title || '', url: t.url || '' }));
        return sendJson(res, 200, { tabs: pages }, req);
      }

      if (parsed.pathname === '/tabs/new' && req.method === 'POST') {
        const body = await readBody(req);
        const safe = sanitizeNavigationUrl(body.url) || 'https://www.google.com';
        if (skipChromeLaunch) {
          return sendJson(
            res,
            200,
            { id: 'mock-tab', url: safe, title: 'Tab' },
            req,
          );
        }
        const created = await cdpFetch(
          `/json/new?${encodeURIComponent(safe)}`,
          'PUT',
        );
        return sendJson(
          res,
          200,
          {
            id: created.id,
            title: created.title || '',
            url: created.url || safe,
          },
          req,
        );
      }

      if (parsed.pathname === '/tabs/close' && req.method === 'POST') {
        const body = await readBody(req);
        if (body.id && !skipChromeLaunch) {
          await cdpFetch(`/json/close/${encodeURIComponent(String(body.id))}`);
        }
        return sendJson(res, 200, { ok: true }, req);
      }

      if (parsed.pathname === '/bookmarks' && req.method === 'GET') {
        return sendJson(
          res,
          200,
          {
            bookmarks: readChromeBookmarksFromProfile(profileDir),
          },
          req,
        );
      }

      sendJson(res, 404, { error: 'Not found' }, req);
    } catch (err) {
      sendJson(res, 500, { error: String(err?.message || err) }, req);
    }
  });

  server.on('upgrade', async (req, socket) => {
    const key = req.headers['sec-websocket-key'];
    if (!key) {
      socket.destroy();
      return;
    }
    const accept = crypto
      .createHash('sha1')
      .update(key + WS_GUID)
      .digest('base64');
    socket.write(
      [
        'HTTP/1.1 101 Switching Protocols',
        'Upgrade: websocket',
        'Connection: Upgrade',
        `Sec-WebSocket-Accept: ${accept}`,
        '',
        '',
      ].join('\r\n'),
    );

    const wsClient = new MinimalWsClient(socket);
    const parsed = new URL(req.url || '/', `http://${host}:${port}`);
    if (!isAuthorized(req, parsed)) {
      wsClient.sendJson({ type: 'error', message: 'Unauthorized: invalid token.' });
      wsClient.close();
      return;
    }
    if (parsed.pathname !== '/session') {
      wsClient.sendJson({ type: 'error', message: 'Unknown WS route' });
      wsClient.close();
      return;
    }

    const reqUrl = sanitizeNavigationUrl(parsed.searchParams.get('url') || '');
    const reqTabId = parsed.searchParams.get('tabId') || '';
    const width = Number(parsed.searchParams.get('w')) || 960;
    const height = Number(parsed.searchParams.get('h')) || 720;

    if (skipChromeLaunch) {
      wsClient.sendJson({
        type: 'ready',
        tabId: 'mock-tab',
        url: reqUrl || 'https://www.google.com',
      });
      wsClient.on('message', (txt) => {
        try {
          const cmd = JSON.parse(txt);
          if (cmd.type === 'navigate') {
            const safe = sanitizeNavigationUrl(cmd.url);
            wsClient.sendJson({ type: 'meta', url: safe || '', title: 'Mock' });
          } else if (cmd.type === 'copySelection') {
            wsClient.sendJson({
              type: 'clipboard',
              text: 'Mock copied text',
              cut: Boolean(cmd.cut),
            });
          } else if (cmd.type === 'paste') {
            wsClient.sendJson({
              type: 'pasted',
              text: String(cmd.text || ''),
            });
          }
        } catch {
          // ignore
        }
      });
      return;
    }

    try {
      const list = await cdpFetch('/json/list');
      const pages = (Array.isArray(list) ? list : []).filter(
        (t) => t.type === 'page' && t.webSocketDebuggerUrl,
      );
      let target = reqTabId ? pages.find((p) => p.id === reqTabId) : null;
      if (!target) {
        const startUrl = reqUrl || 'https://www.google.com';
        target = await cdpFetch(
          `/json/new?${encodeURIComponent(startUrl)}`,
          'PUT',
        );
      }

      const session = new CdpTabSession(wsClient, target.webSocketDebuggerUrl, {
        width,
        height,
      });
      await session.start();
      wsClient.sendJson({
        type: 'ready',
        tabId: target.id,
        url: target.url || reqUrl || '',
      });
      if (reqUrl && target.url !== reqUrl) {
        await session.handleClientCommand({ type: 'navigate', url: reqUrl });
      }
      wsClient.on('message', (txt) => {
        try {
          const cmd = JSON.parse(txt);
          session.handleClientCommand(cmd).catch((err) => {
            wsClient.sendJson({
              type: 'error',
              message: String(err?.message || err),
            });
          });
        } catch {
          // ignore
        }
      });
      wsClient.on('close', () => session.dispose());
    } catch (err) {
      wsClient.sendJson({
        type: 'error',
        message: `Chrome session failed: ${err?.message || err}`,
      });
      wsClient.close();
    }
  });

  await new Promise((resolve) => server.listen(port, host, resolve));

  return {
    server,
    port,
    host,
    profileDir,
    async close() {
      await new Promise((resolve) => server.close(resolve));
      if (chromeProc && !chromeProc.killed) {
        try {
          chromeProc.kill();
        } catch {
          // ignore
        }
      }
    },
  };
}

// CLI entry point (use fileURLToPath so spaces in Windows paths never break matching).
const isMain =
  Boolean(process.argv[1]) &&
  path.resolve(process.argv[1]) ===
    path.resolve(fileURLToPath(import.meta.url));

if (isMain) {
  const args = process.argv.slice(2);
  const getArg = (flag, fallback) => {
    const i = args.indexOf(flag);
    return i >= 0 && args[i + 1] ? args[i + 1] : fallback;
  };
  const port = Number(getArg('--port', process.env.PORT || '9333'));
  const cdpPort = Number(getArg('--cdp-port', process.env.CDP_PORT || '9222'));
  const profileDir = getArg(
    '--profile-dir',
    process.env.PROFILE_DIR || defaultProfileDir(),
  );
  const chromePath = getArg('--chrome-path', '');
  const visible = args.includes('--visible');

  startChromeBridgeServer({
    port,
    cdpPort,
    profileDir,
    chromePath: chromePath || undefined,
    visible,
  })
    .then((handle) => {
      console.log(
        `[Varian Chrome Bridge] Live on http://${handle.host}:${handle.port}`,
      );
      console.log(`[Varian Chrome Bridge] Persistent profile: ${handle.profileDir}`);
      console.log(
        '[Varian Chrome Bridge] Open Varian Browser panel or any Browser card on canvas to connect.',
      );
      process.on('SIGINT', async () => {
        await handle.close();
        process.exit(0);
      });
    })
    .catch((err) => {
      console.error('[Varian Chrome Bridge] Failed:', err.message || err);
      process.exit(1);
    });
}
