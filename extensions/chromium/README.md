# Tivra Chromium Extension

Manifest V3 extension for Chrome-compatible browsers. It emits `tab_active`, `tab_blur`, `window_blur`, `idle_start`, `idle_end`, and 10s `heartbeat` events, then forwards them to the Tivra macOS receiver.

The localhost fallback receiver is built into the macOS app itself. When `FocusFlow.app` is running, it listens on `http://127.0.0.1:4242/events` and accepts signed extension event POSTs without any extra dev proxy.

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

## Security and privacy

- Native Messaging stays first in the transport order.
- If Native Messaging fails, the extension falls back to signed localhost HTTP.
- Localhost requests include `X-Tivra-Timestamp`, `X-Tivra-Nonce`, and `X-Tivra-Signature`.
- The shared localhost signing secret is fetched from `GET /auth/bootstrap` only in explicit dev mode and then cached in extension storage.
- Default browser payload minimization sends domain + tab/window ids, clears title, strips URL query/fragment, and reduces URL to origin only.
- Production recommendation: disable localhost bootstrap and rely on Native Messaging whenever available.

## Transport configuration

Defaults live in [`src/config.ts`](/Users/diego/Documents/proyectos/focusflow/extensions/chromium/src/config.ts):

- Native Messaging host: `com.tivra.host`
- Localhost fallback endpoint: `http://127.0.0.1:4242/events`
- Localhost bootstrap endpoint: `http://127.0.0.1:4242/auth/bootstrap`
- Payload minimization: `true`
- Idle threshold: `60s`

Override them from the service worker console without rebuilding:

```js
await chrome.storage.local.set({
  nativeHostName: 'com.example.tivra',
  fallbackEndpoint: 'http://127.0.0.1:4242/events',
  bootstrapEndpoint: 'http://127.0.0.1:4242/auth/bootstrap',
  minimizePayload: true,
  preferHttpFallback: false
})
```

To force HTTP-only dev mode:

```js
await chrome.storage.local.set({
  preferHttpFallback: true
})
```

Bootstrap details:

- `TIVRA_ENABLE_LOCALHOST_BOOTSTRAP=1` must be set when launching the macOS app.
- The endpoint is localhost-only, valid for one successful fetch, and expires 60 seconds after the receiver starts.
- After bootstrap, the extension signs fallback requests locally and retries with jittered backoff.

## Local fallback smoke test

1. Build and launch the macOS app:

```bash
cd apps/macos
TIVRA_ENABLE_LOCALHOST_BOOTSTRAP=1 DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project FocusFlow.xcodeproj -scheme FocusFlow -derivedDataPath /tmp/focusflow-derived build
open /tmp/focusflow-derived/Build/Products/Debug/FocusFlow.app
```

2. Bootstrap the secret and send a signed sample event:

```bash
export TIVRA_SECRET="$(curl -fsS http://127.0.0.1:4242/auth/bootstrap | python3 -c 'import json,sys; print(json.load(sys.stdin)[\"secret\"])')"
export TIVRA_BODY='{"type":"heartbeat","ts":1710000000123,"source":"chromium","payload":{"domain":"openai.com","tabId":"tab-1","durationMs":10000}}'
export TIVRA_TS="$(python3 -c 'import time; print(int(time.time()))')"
export TIVRA_NONCE="$(python3 -c 'import uuid; print(uuid.uuid4())')"
export TIVRA_SIG="$(printf 'POST\n/events\n%s\n%s\n%s' \"$TIVRA_TS\" \"$TIVRA_NONCE\" \"$TIVRA_BODY\" | openssl dgst -sha256 -hmac \"$TIVRA_SECRET\" -binary | xxd -p -c 256)"

curl -i \
  -X POST http://127.0.0.1:4242/events \
  -H 'Content-Type: application/json' \
  -H "X-Tivra-Timestamp: $TIVRA_TS" \
  -H "X-Tivra-Nonce: $TIVRA_NONCE" \
  -H "X-Tivra-Signature: $TIVRA_SIG" \
  -d "$TIVRA_BODY"
```

Expected response:

```json
{"ok":true}
```

Unsigned request rejection:

```bash
curl -i \
  -X POST http://127.0.0.1:4242/events \
  -H 'Content-Type: application/json' \
  -d "$TIVRA_BODY"
```

Expected rejection status: `401 Unauthorized`

Clear overrides:

```js
await chrome.storage.local.remove([
  'nativeHostName',
  'fallbackEndpoint',
  'bootstrapEndpoint',
  'minimizePayload',
  'localhostSigningSecret',
  'preferHttpFallback'
])
```

## Compatibility notes

- Chrome: baseline target; Native Messaging and localhost fallback are supported.
- Edge: should work unchanged; Native Messaging host registration uses Edge-specific host install paths on macOS.
- Brave: should work unchanged, but Brave may suspend inactive service workers more aggressively during battery-saving modes.
- Arc: extension APIs are Chromium-compatible; loading is done through the Chrome extensions page. Arc-specific UI does not affect the background worker.

Known limitation for this MVP: 10s heartbeats use a service-worker timer, so long periods of browser suspension can delay heartbeats until the worker wakes again.
