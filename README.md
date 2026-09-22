# varian

A Flutter canvas application.

## GLB 3D model nodes

The canvas accepts `.glb` files only. Use **Media & Cards → 3D Model (GLB)** to upload a model, or drag one from the operating system file manager onto the canvas. Files are validated before import and limited to 100 MB. Imported bytes are stored locally first, while Supabase storage receives an optional copy when cloud sync is configured. Canvas JSON stores model metadata and durable artifact references, not large runtime byte buffers.

Model nodes show the real GLB preview as soon as they are visible. The selected node enables orbit, zoom, pan, auto-rotate, and animation controls; unselected nodes use a lighter one-shot renderer and remain selectable without moving the canvas node. Drag the selected model header to move the canvas node. Inside a selected viewer, left-drag orbits, middle-drag and wheel zoom, right-drag or `Shift + drag` pans, and the compact control dock provides zoom, pan, four-way orbit, reset, and auto-rotate actions. The selection box follows the full GLB card, including its header and footer. If the renderer cannot initialize, including the current Linux `three_js`/Angle compatibility limitation, the model remains as a usable fallback card with retry and metadata controls.

The model inspector also provides Sketchfab-style wireframe colors, single/double-sided rendering, `3D`, `3D + 2D`, and `2D` UV views, final/no-post-processing render modes, material-channel previews, matcap/wireframe/vertex-normal geometry overlays, and a UV checker. `finalRender` uses an app-owned studio light rig and ACES tone mapping to keep metallic and textured materials readable; it does not promise pixel-identical Sketchfab output because Sketchfab supplies its own HDR environment and post-processing. Render, material, geometry, wireframe, and UV display modes share one global selection, so choosing one automatically clears the others; viewport, background, sidedness, and auto-rotate remain independent. `Transparent background` keeps the viewer RGBA and removes the card fill so the model can sit directly on the canvas; Windows uses the ANGLE D3D surface-producer path to keep the renderer and Flutter on a shared surface without incomplete FBO attachments, and preview/overlay colors follow the active light or dark canvas tokens. These display choices are persisted with the canvas node; texture-backed channels use the GLB's actual maps and scalar channels show an explicit fallback when the asset has no map. ANGLE previews disable texture mipmap generation and transmission passes when necessary to avoid unsupported framebuffer formats.

## AI Creative Engine on Web

The Web build sends AI requests through the browser. Configure an HTTPS OpenAI-compatible endpoint or a same-origin `/v1` proxy. Choose `Image API Mode` in backend settings: `Auto` tries compatible image routes and falls back only when a route is unsupported, while `Responses`, `Chat Completions`, and `Images Generations` force one endpoint. The model identifier is passed through exactly as entered, including custom 9router combos. The server must support `OPTIONS` and `POST` for:

- `/v1/images/generations`
- `/v1/images/edits`
- `/v1/responses`
- `/v1/chat/completions`

For the application origin, allow the required methods and headers: `Authorization`, `Content-Type`, and `Accept`. Do not use `Access-Control-Allow-Origin: *` for a production credentialed setup. The selected source image URL must also permit browser CORS, or the LinkCard must provide a `data:image/...` source.

### Link Card preview on Web

The Web build uses the anonymous Supabase Edge Function at `supabase/functions/link-preview` to avoid third-party CORS restrictions. Desktop keeps the direct network path. The function supports HTML pages, redirects, direct images, favicons, and `og:image` assets.

Deploy after linking the Supabase project:

```bash
supabase link --project-ref YOUR_PROJECT_REF
supabase db push --linked --yes
supabase functions deploy link-preview --use-api
```

The database migration creates `projects`, `canvas_snapshots`, and `comments`, which are required for cloud autosave and collaboration. Anonymous access is enabled for the current local-user mode; add authentication and narrower RLS policies before production use.

Set the function secret `ALLOWED_ORIGINS` to a comma-separated list of allowed Web origins, for example `https://app.example.com,http://localhost:8080`. Leave it unset only for local development; an unset value allows all origins. The function rejects local/private destinations, limits redirects to 3, limits upstream responses to 1 MB, times out upstream requests after 8 seconds, and rate-limits each client bucket to 30 requests per minute.

`http://localhost:20128` refers to the computer running the browser, not the computer hosting the desktop application. Use localhost only for local development with the AI server running on the same machine and configured for CORS. If the Web app is served over HTTPS, an HTTP remote endpoint can be blocked as mixed content; use HTTPS or a same-origin proxy.

Provider API keys are visible to browser users when entered directly in the Web client. For production, use an authenticated same-origin server proxy that keeps provider keys server-side, restricts upstreams and origins, limits request size/rate, and redacts logs.

## Image-to-video provider

Image-to-video uses the user's OpenAI-compatible Videos API directly on Windows, Web, and Android. The provider must support:

```text
POST /v1/videos
GET  /v1/videos/{id}
GET  /v1/videos/{id}/content
```

The create request is multipart and sends `model`, `prompt`, `seconds`, `size`, and one `input_reference` image. The client polls every two seconds for up to five minutes, downloads the completed MP4, displays it as a canvas video card, and provides a Download action.

Configure the provider in Backend Settings:

- `Video Provider Mode`: OpenAI-compatible Videos API.
- `Video API Key`: optional override; empty uses the general AI key.
- `Video API Base URL`: optional override; empty uses the general AI base URL.
- `Video Model Identifier`: required for video generation.

The `Test Video API` action only requests `/models` when available and never creates a paid video job. OpenAI-compatible is a protocol shape, not a guarantee that a provider supports video; unsupported providers return a clear error instead of retrying another endpoint.

Native video API keys use secure storage. Web keeps the video key only for the current session; browser users can inspect credentials entered directly in the Web app. Use an authenticated same-origin proxy when the key must remain server-side. Provider pricing, credits, and rate limits belong to the configured provider.

Generated MP4 files are cached locally on Windows and Android and can be downloaded to a user-selected location. Web uses an in-memory session artifact. API keys are never stored in canvas data, cloud sync, job history, logs, or video URLs.

A deterministic FFmpeg still-image fallback is not bundled in this build. It does not provide semantic AI animation.

Run local checks:

```bash
flutter test test/features/ai test/features/backend_sync_test.dart
flutter analyze
flutter build web --release
flutter build windows --release
```

## Getting Started

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)
