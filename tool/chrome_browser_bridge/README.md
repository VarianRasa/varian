# Varian Chrome Browser Engine (Remote / Docker)

Runs a real Chromium browser with a persistent user profile and streams live interactive tabs to Varian's **Built-in Browser** panel and canvas **Browser** cards over HTTP + WebSocket (Chrome DevTools Protocol).

> **Important security note:** This engine uses one persistent Chrome profile (`PROFILE_DIR`). Protect it with `BRIDGE_TOKEN` for personal/team use. Do **not** let untrusted public users log into personal Google accounts inside a shared container; for public users, keep the Hybrid mode (`Search` + `Live View` + `Paste`) and offer the Desktop `.exe` / Android `.apk` downloads.

## Option 1: Local Docker + Cloudflare Quick Tunnel (Free, no credit card, zero subscription)
One-command launcher (builds the Docker image, starts Chromium with a persistent volume, prints a strong random `BRIDGE_TOKEN`, and opens a free `https://*.trycloudflare.com` tunnel if `cloudflared` is installed):
```powershell
.\tool\run_free_chrome_cloud.ps1
```
Install `cloudflared` once (free, no account needed): `winget install --id Cloudflare.cloudflared -e`.

## Option 1b: Render Blueprint (Free tier, no credit card, 512 MB RAM)
Connect your GitHub repository to Render using the root [`render.yaml`](../../render.yaml) blueprint. Render auto-generates `BRIDGE_TOKEN` and serves HTTPS/WSS automatically (note: free tier sleeps after 15 min idle and has 512 MB RAM, which is tight for heavy websites).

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

## Option 3: Hugging Face Spaces (Requires HF PRO)
> Verified via HF API (`402 Payment Required`): Hugging Face now allows only **Static** Spaces on the free tier; **Docker / Gradio** Spaces on `cpu-basic` require a **Hugging Face PRO** subscription.

If you have HF PRO, use the ready-made files in `hf_space/` (`README.md`, `Dockerfile`, `server.mjs`) and set the `BRIDGE_TOKEN` secret in **Space Settings > Variables and secrets**.

## Option 4: Local Windows Dev (no Docker needed)
```powershell
.\tool\run_chrome_bridge.ps1
```
