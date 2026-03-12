# Tivra Firefox / Zen Extension

WebExtension package for Firefox-compatible browsers, including Zen. It mirrors the Chromium extension behavior as closely as Firefox permits: `tab_active`, `tab_blur`, `window_blur`, `idle_start`, `idle_end`, and 10s `heartbeat` events are emitted from the background script and forwarded to the Tivra macOS receiver.

Transport semantics match Chromium:

- Native Messaging is attempted first when the browser supports it and the host is installed.
- Signed localhost fallback sends `POST http://127.0.0.1:4242/events`.
- The fallback bootstrap flow fetches `GET http://127.0.0.1:4242/auth/bootstrap`, caches `localhostSigningSecret`, and retries with the same cooldown and backoff rules used by the Chromium extension.

## Build

From the repo root:

```bash
npm run build --workspace @tivra/firefox-extension
```

Run tests:

```bash
npm run test --workspace @tivra/firefox-extension
```

## Load temporarily

1. Build the extension.
2. Open:
   - Firefox: `about:debugging#/runtime/this-firefox`
   - Zen: `about:debugging#/runtime/this-firefox`
3. Choose `Load Temporary Add-on`.
4. Select [`extensions/firefox/manifest.json`](/Users/diego/Documents/proyectos/focusflow/extensions/firefox/manifest.json).

The manifest stays at the package root and the background script is loaded from `dist/background.js`.

For a permanent install, package/sign the add-on normally for Firefox distribution. The included Gecko extension ID is `tivra-extension-firefox@tivra.app`, which should also be added to the macOS native host manifest `allowed_extensions` list for Native Messaging.

## Native Messaging setup (Firefox/Zen)

Install the local native host bridge:

```bash
cd extensions/firefox/native-host
./install-native-host.sh
```

This installs `com.tivra.host` manifests to:

- `~/Library/Application Support/Mozilla/NativeMessagingHosts/com.tivra.host.json`
- `~/Library/Application Support/Zen/NativeMessagingHosts/com.tivra.host.json`

If you use temporary add-ons in `about:debugging`, keep the extension ID as `tivra-extension-firefox@tivra.app` (already set in `manifest.json`).

## Permissions

- `tabs`: read active tab metadata and detect tab switches
- `idle`: detect `idle_start` / `idle_end`
- `storage`: store transport configuration overrides and the localhost signing secret
- `nativeMessaging`: send events to the macOS native host when Firefox/Zen supports it
- Host access for `http://127.0.0.1:4242/*` and `http://localhost:4242/*`: signed localhost fallback transport

## Transport configuration

Defaults live in [`src/config.ts`](/Users/diego/Documents/proyectos/focusflow/extensions/firefox/src/config.ts):

- Native Messaging host: `com.tivra.host`
- Localhost fallback endpoint: `http://127.0.0.1:4242/events`
- Localhost bootstrap endpoint: `http://127.0.0.1:4242/auth/bootstrap`
- Payload minimization: `true`
- Idle threshold: `60s`

Override them from the background page console without rebuilding:

```js
await browser.storage.local.set({
  nativeHostName: 'com.example.tivra',
  fallbackEndpoint: 'http://127.0.0.1:4242/events',
  bootstrapEndpoint: 'http://127.0.0.1:4242/auth/bootstrap',
  minimizePayload: true,
  preferHttpFallback: false
})
```

To force HTTP-first dev mode:

```js
await browser.storage.local.set({
  preferHttpFallback: true
})
```

Clear overrides:

```js
await browser.storage.local.remove([
  'nativeHostName',
  'fallbackEndpoint',
  'bootstrapEndpoint',
  'minimizePayload',
  'localhostSigningSecret',
  'preferHttpFallback'
])
```

## Notes

- Firefox/Zen use a persistent background script here instead of Chromium’s MV3 service worker to keep lifecycle behavior stable for heartbeat emission and Native Messaging.
- The localhost fallback remains signed and localhost-only; unsigned requests should be rejected by the app receiver.
- Native Messaging still requires manual host registration on macOS for Firefox-compatible browsers.
