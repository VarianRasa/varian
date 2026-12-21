---
title: Varian Chrome Engine
emoji: 🌐
colorFrom: blue
colorTo: indigo
sdk: docker
app_port: 7860
pinned: false
---

# Varian Chrome Engine (Hugging Face Spaces - Free 16 GB)

This Space runs Varian's Docker Chrome Browser Engine on port `7860`.

## Setup
1. Create a new **Docker** Space at https://huggingface.co/new-space (CPU Basic **16 GB RAM**, free).
2. Upload:
   - `Dockerfile` (from this folder)
   - `server.mjs` (from `tool/chrome_browser_bridge/server.mjs`)
   - `README.md` (this file)
3. Go to **Space Settings > Variables and secrets > New secret**:
   - Name: `BRIDGE_TOKEN`
   - Value: a strong random password (never share publicly).
4. Once status shows **Running**, copy your Space direct URL:
   `https://<your-username>-<your-space>.hf.space`
5. In Varian Web (`varian.pages.dev`), open **Browser > Hybrid / Remote Chrome Engine**, paste the URL and your `BRIDGE_TOKEN`, and click **Connect**.

> Note: Keep your Space token private. Free CPU Basic Spaces sleep after inactivity and wake on demand. Do not share one Chrome profile across untrusted public users who log in to personal Google accounts.
