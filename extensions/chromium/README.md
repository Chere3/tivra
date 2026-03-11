# Tivra Chromium Extension

Manifest V3 extension for Chrome-compatible browsers. It emits `tab_active`, `tab_blur`, `window_blur`, `idle_start`, `idle_end`, and 10s `heartbeat` events, then forwards them to the Tivra macOS receiver.

The localhost fallback receiver is now built into the macOS app itself. When `FocusFlow.app` is running, it listens on `http://127.0.0.1:4242/events` and accepts extension event POSTs without any extra dev proxy.

## Build

From the repo root:

```bash
npm run build --workspace @tivra/chromium-extension
```

This package uses Node 25's built-in TypeScript stripping for the build step, so it does not require a local `tsc` install for this MVP.

Run tests:

```bash
npm run test --workspace @tivra/chromium-extension
```

## Load unpacked

1. Build the extension.
2. Open the browser extensions page:
   - Chrome: `chrome://extensions`
   - Edge: `edge://extensions`
   - Brave: `brave://extensions`
   - Arc: `chrome://extensions`
3. Enable Developer Mode.
4. Choose `Load unpacked`.
5. Select [`extensions/chromium`](/Users/diego/Documents/proyectos/focusflow/extensions/chromium).

The manifest stays at the package root and the built service worker is loaded from `dist/service-worker.js`.

## Permissions

- `tabs`: read active tab metadata and detect tab switches
- `idle`: detect `idle_start` / `idle_end`
- `storage`: store transport configuration overrides
- `nativeMessaging`: send events to the macOS native host
- Host permissions for `http://127.0.0.1:4242/*` and `http://localhost:4242/*`: localhost fallback transport

## Transport configuration

Defaults live in [`src/config.ts`](/Users/diego/Documents/proyectos/focusflow/extensions/chromium/src/config.ts):

- Native Messaging host: `com.tivra.host`
- Localhost fallback endpoint: `http://127.0.0.1:4242/events`
- Idle threshold: `60s`

Override them from the service worker console without rebuilding:

```js
await chrome.storage.local.set({
  nativeHostName: 'com.example.tivra',
  fallbackEndpoint: 'http://127.0.0.1:4242/events',
  preferHttpFallback: false
})
```

To force HTTP-only dev mode:

```js
await chrome.storage.local.set({
  preferHttpFallback: true
})
```

## Local fallback smoke test

1. Build and launch the macOS app:

```bash
cd apps/macos
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project FocusFlow.xcodeproj -scheme FocusFlow -derivedDataPath /tmp/focusflow-derived build
open /tmp/focusflow-derived/Build/Products/Debug/FocusFlow.app
```

2. Send a sample event:

```bash
curl -i \
  -X POST http://127.0.0.1:4242/events \
  -H 'Content-Type: application/json' \
  -d '{
    "type":"heartbeat",
    "ts":1710000000123,
    "source":"chromium",
    "payload":{"domain":"openai.com","tabId":"tab-1","durationMs":10000}
  }'
```

Expected response:

```json
{"ok":true}
```

Clear overrides:

```js
await chrome.storage.local.remove([
  'nativeHostName',
  'fallbackEndpoint',
  'preferHttpFallback'
])
```

## Compatibility notes

- Chrome: baseline target; Native Messaging and localhost fallback are supported.
- Edge: should work unchanged; Native Messaging host registration uses Edge-specific host install paths on macOS.
- Brave: should work unchanged, but Brave may suspend inactive service workers more aggressively during battery-saving modes.
- Arc: extension APIs are Chromium-compatible; loading is done through the Chrome extensions page. Arc-specific UI does not affect the background worker.

Known limitation for this MVP: 10s heartbeats use a service-worker timer, so long periods of browser suspension can delay heartbeats until the worker wakes again.
