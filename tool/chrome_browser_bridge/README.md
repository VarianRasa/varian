# Varian Chrome Browser Bridge

Runs a real Google Chrome / Microsoft Edge browser engine with a persistent user profile (`--user-data-dir`) and streams live interactive tabs to Varian's Built-in Browser panel and canvas Browser cards over local loopback (`127.0.0.1:9333`) using the official Chrome DevTools Protocol (CDP).

## Why this exists
Standard web browsers block third-party sites (Google Sign-In, Pinterest, Figma, GitHub) from rendering inside HTML `<iframe>` elements via `X-Frame-Options` and `CSP`. Running this local Chromium bridge (or running the native Windows desktop Varian app with Edge WebView2) gives Varian a genuine Chrome engine with persistent cookies, saved passwords, bookmarks, downloads, and `chrome://settings`.

## Quick start (zero npm install required)

```powershell
.\tool\run_chrome_bridge.ps1
```

To also show the desktop Chrome window (useful for passkeys or OS download dialogs):

```powershell
.\tool\run_chrome_bridge.ps1 -Visible
```

## Security
- Listens only on loopback `127.0.0.1:9333` by default.
- Uses a dedicated persistent Chrome profile (`%LOCALAPPDATA%\Varian\ChromeProfile`).
- Allows only `http://`, `https://`, `about:blank`, and safe `chrome://` settings/bookmarks/downloads/history/password-manager URLs.
