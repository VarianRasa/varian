# Varian Chrome Browser Engine (Remote / Docker)

Runs a real Chromium browser with a persistent user profile and streams live interactive tabs to Varian's **Built-in Browser** panel and canvas **Browser** cards over HTTP + WebSocket (Chrome DevTools Protocol).

## Option 1: Docker on your own PC (free)

```powershell
docker build -t varian-chrome-engine tool/chrome_browser_bridge
docker run --rm -p 9333:9333 `
  -e BRIDGE_TOKEN="change-me-secret-token" `
  -v varian_chrome_profile:/data/chrome-profile `
  varian-chrome-engine
```

Expose it securely with HTTPS/WSS using **Cloudflare Tunnel** (`cloudflared tunnel --url http://127.0.0.1:9333`), then paste the tunnel URL and `BRIDGE_TOKEN` in Varian's **Browser > Remote Chrome Engine** settings.

## Option 2: Deploy Docker to a Cloud VPS
Deploy `tool/chrome_browser_bridge/Dockerfile` to any Docker host (e.g. Oracle Cloud Always Free ARM VM, Fly.io, Railway, DigitalOcean). Always set `BRIDGE_TOKEN` and serve behind HTTPS/WSS so strangers cannot control your browser.

## Option 3: Native Windows Desktop / Local Dev (no Docker needed)

```powershell
.\tool\run_chrome_bridge.ps1
```

## Security
- Always set `BRIDGE_TOKEN` when binding to `0.0.0.0` or exposing behind a tunnel/domain.
- Dedicated persistent profile (`/data/chrome-profile` in Docker, `%LOCALAPPDATA%\Varian\ChromeProfile` on Windows).
- Allows only `http://`, `https://`, `about:blank`, and safe `chrome://` settings/bookmarks/downloads/history/password-manager URLs.
