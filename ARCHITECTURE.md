# Tivra — Architecture

## Overview

Tivra is a monorepo containing a native macOS app, browser extensions, and a marketing landing page. All data stays local by default (local-first, privacy-first).

```
tivra/
  apps/
    macos/          # Native macOS app (Swift/SwiftUI) — ex FocusFlow
    landing/        # Marketing site (Next.js)
  extensions/
    chromium/       # Chrome, Edge, Brave, Arc (Manifest V3)
    firefox/        # Firefox, Zen (WebExtension API)
  packages/
    event-schema/   # Canonical event types (TypeScript)
    analytics/      # Focus score engine, session aggregation
    ui/             # Shared design system (tokens, icons, components)
    config/         # Shared TS/ESLint/Prettier config
  infra/
    scripts/        # Dev, build, and release scripts
  docs/             # Technical documentation
```

## Data Flow

```
Browser tab active
       │
  Extension (Chromium/Firefox)
       │  heartbeat + tab_active events
       ↓
  Native Messaging / localhost (secure)
       │
  macOS app (event receiver + aggregator)
       │
  SQLite (local, encrypted)
       │
  Analytics engine (focus score, sessions, habits)
       │
  SwiftUI Dashboard (timeline, insights, focus sessions)
```

## Event Schema (v1)

All events share a canonical structure defined in `packages/event-schema`:

```typescript
interface TivraEvent {
  type: 'tab_active' | 'tab_blur' | 'window_blur' | 'idle_start' | 'idle_end' | 'heartbeat'
  ts: number          // unix ms
  source: 'chromium' | 'firefox' | 'safari' | 'macos'
  payload: TabPayload | IdlePayload | HeartbeatPayload
}

interface TabPayload {
  domain: string      // e.g. "github.com"
  title: string
  tabId: string
  windowId: string
  url: string         // stripped to domain+path
}
```

## Focus Score Model

Tivra computes three key metrics per session:

| Metric | Description |
|---|---|
| **Focus** | % of time in sustained blocks (>15 min on same domain/context) |
| **Drift** | Time in low-value or distraction domains |
| **Fragmentation** | Context switches per hour |

These feed into the weekly narrative: "This week you had 4 deep work blocks but switched context 87 times."

## Local Storage

- **SQLite** via GRDB (macOS) for all events and aggregates
- No cloud sync in v1 (local-first guarantee)
- Export as JSON/CSV on demand

## Browser Extension Architecture

```
Extension (background service worker)
  → tracks tab focus/blur/active events
  → sends heartbeat every 10s when active
  → uses Native Messaging to talk to macOS app
  → falls back to localhost:4242 if native messaging unavailable
```

## Tech Stack

| Layer | Tech |
|---|---|
| macOS app | Swift 6, SwiftUI, GRDB |
| Browser extensions | TypeScript, Manifest V3 (Chromium), WebExtension (Firefox) |
| Landing | Next.js, Tailwind CSS |
| Shared packages | TypeScript |
| Build | Turborepo |
| CI | GitHub Actions |
