# Varian Chrome Browser Engine (Remote / Docker)

Runs a real Chromium browser with a persistent user profile and streams live interactive tabs to Varian's **Built-in Browser** panel and canvas **Browser** cards over HTTP + WebSocket (Chrome DevTools Protocol).

> **Important security note:** This engine uses one persistent Chrome profile (`PROFILE_DIR`). Protect it with `BRIDGE_TOKEN` for personal/team use. Do **not** let untrusted public users log into personal Google accounts inside a shared container; for public users, keep the Hybrid mode (`Search` + `Live View` + `Paste`) and offer the Desktop `.exe` / Android `.apk` downloads.

## Option 1: Hugging Face Spaces (Free 16 GB RAM, no credit card)
Use the ready-made files in `hf_space/` (`README.md`, `Dockerfile`) plus `server.mjs`:
1. Create a **Docker** Space on Hugging Face (`CPU Basic` 16 GB, free).
2. Upload `hf_space/README.md`, `hf_space/Dockerfile`, and `server.mjs`.
3. Add a secret named `BRIDGE_TOKEN` in **Space Settings > Variables and secrets**.
4. Connect Varian Web to `https://<user>-<space>.hf.space` with that token.

## Option 2: Oracle Cloud Always Free (12 GB ARM VM, 24/7 Docker + HTTPS)
1. Provision an Ubuntu ARM VM (Always Free) and install Docker + Docker Compose.
2. Open TCP ports `80` and `443` in the VCN security list and OS firewall.
3. Point a domain (e.g. `browser.yourdomain.com`) to the VM's public IP.
4. Copy `tool/chrome_browser_bridge/` to the VM and run:
   ```sh
   export BROWSER_DOMAIN="browser.yourdomain.com"
   export BRIDGE_TOKEN="replace-with-strong-random-token"
   docker compose up -d --build
   ```
5. Connect Varian Web to `https://browser.yourdomain.com` with your `BRIDGE_TOKEN`.

## Option 3: Local Docker + Cloudflare Tunnel (Free while PC is on)
```powershell
docker build -t varian-chrome-engine tool/chrome_browser_bridge
docker run --rm -p 9333:9333 `
  -e BRIDGE_TOKEN="change-me-secret-token" `
  -v varian_chrome_profile:/data/chrome-profile `
  varian-chrome-engine
```
Expose securely via `cloudflared tunnel --url http://127.0.0.1:9333`.

## Option 4: Local Windows Dev (no Docker needed)
```powershell
.\tool\run_chrome_bridge.ps1
```
