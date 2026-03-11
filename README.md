# Tivra

> Attention intelligence for modern work.

Tivra tracks your digital activity across all browsers and native apps, understands your focus habits, and helps you build more deep work — privately, on your Mac.

## What makes Tivra different

- **Cross-browser tracking** — Chrome, Edge, Brave, Arc, Firefox, Zen. Not just Safari.
- **Habit-based focus sessions** — sessions adapt to your real patterns, not generic timers.
- **Local-first** — all data stays on your machine. Always.
- **Actionable insights** — not dashboards full of numbers, but clarity on what's actually happening.

## Monorepo structure

```
tivra/
  apps/
    macos/          # Native macOS app (Swift/SwiftUI)
    landing/        # Marketing site (Next.js)
  extensions/
    chromium/       # Chrome, Edge, Brave, Arc (Manifest V3)
    firefox/        # Firefox, Zen (WebExtension API)
  packages/
    event-schema/   # Canonical event types
    analytics/      # Focus score engine
    ui/             # Design system
    config/         # Shared configs
  docs/             # Technical documentation
```

## Status

🚧 **Active development** — currently in Phase 1 (foundation).

See [ROADMAP.md](./ROADMAP.md) for the full plan.

## Docs

- [BRAND.md](./BRAND.md) — brand brief, positioning, tone
- [ARCHITECTURE.md](./ARCHITECTURE.md) — technical architecture and data flow
- [ROADMAP.md](./ROADMAP.md) — 6-week plan and phase gates

## Requirements

- macOS 14+
- Swift 6 / Xcode 16+
- Node.js 20+ (for extensions and landing)

## Debug Console

Set `TIVRA_DEBUG_LOGS=1` before launching Tivra from Terminal to print structured pipeline traces to the console.

```bash
cd apps/macos
TIVRA_DEBUG_LOGS=1 open .build-xcode/Build/Products/Debug/FocusFlow.app
```

Each line is emitted as `ISO_TIMESTAMP CATEGORY LEVEL {json}` and covers frontmost app detection, idle transitions, browser merge decisions, session segmentation, and storage fetch/insert activity.

## Localhost Fallback Receiver

The macOS app now includes the extension fallback receiver directly. While `FocusFlow.app` is running, it binds only to `127.0.0.1:4242` and accepts `POST /events` with the Tivra event JSON shape.

Smoke test:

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

Expected success body:

```json
{"ok":true}
```

## License

MIT
