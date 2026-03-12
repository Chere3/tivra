# Tivra — Roadmap

## Vision
Build the best attention intelligence platform for Mac power users: cross-browser tracking, habit-based focus sessions, and actionable insights — all local-first.

## North Star Metric
> **Sustained deep work blocks per week** (target: user increases this by ≥20% in 30 days)

---

## Phase 1 — Foundation (Weeks 1–2)

### Week 1 — Event schema + local storage
- [ ] Define canonical `TivraEvent` schema in `packages/event-schema`
- [x] Set up SQLite database via GRDB in macOS app
- [x] Implement event ingestion pipeline (receive → validate → store)
- [x] Unit tests for event schema and storage layer
- [ ] Monorepo setup with Turborepo (build, lint, type-check)

### Week 2 — Chromium extension v1
- [x] Background service worker (Manifest V3)
- [x] Track: `tab_active`, `tab_blur`, `window_blur`, `idle_start/end`
- [x] Heartbeat every 10s while tab is active
- [x] Native Messaging bridge → macOS app
- [x] Fallback: localhost:4242 (for dev/non-native mode)
- [ ] Manual validation on Chrome, Edge, Brave, Arc
- [x] Compatibility notes for Chrome, Edge, Brave, Arc

---

## Phase 2 — macOS Watcher + Basic UI (Weeks 3–4)

### Week 3 — macOS app watcher
- [x] Track frontmost app (NSWorkspace)
- [x] Track idle / AFK (IOKit HID idle time)
- [x] Merge browser events + app events into unified timeline
- [x] Deduplicate and resolve conflicts (e.g. browser is frontmost app)
- [x] Session segmentation (gap > 5 min = new session)

### Week 4 — Timeline + Focus Sessions v1
- [ ] Daily timeline view (app + domains, color-coded)
- [ ] Top apps / top domains today
- [ ] Focus session launcher (replaces FocusFlow Pomodoro core)
- [ ] Session stats: duration, apps used, sites visited
- [ ] Menu bar widget: current session status
- [ ] Extension companion status UI (Apple-style) with connection health, active transport, and last event diagnostics
- [ ] Extension mini-dashboard parity (read-only) with app core cards: timeline snapshot, top domains/apps, current session state
- [ ] Shared design tokens between app + extensions to keep visual parity (glass, spacing, typography, color semantics)

---

## Focus Sessions Pro Track (empresa-grade)

### Objetivo
Que Tivra no solo mida enfoque, sino que **ejecute sesiones de enfoque activas** estilo Raycast/RescueTime: iniciar sesión, bloquear distracciones, y aplicar reglas por perfil.

### Pro Sprint A — Focus Session Engine v2
- [ ] Session templates: Deep Work, Admin, Study, Custom
- [ ] Session states: `planned`, `running`, `paused`, `completed`, `aborted`
- [ ] Quick launcher global (hotkey + menubar) para iniciar sesión en <3s
- [ ] Reglas por sesión: allowlist/blocklist de apps y dominios
- [ ] Persistencia local de sesiones (SQLite) + métricas básicas por sesión

### Pro Sprint B — Blocking & Enforcement (macOS)
- [ ] Soft block: nudges + interstitial para dominios/apps distractoras
- [ ] Hard block opcional con cooldown configurable
- [ ] Block profiles por contexto (Work, Study, Personal)
- [ ] Break windows y grace periods para evitar fricción excesiva
- [ ] Auditoría local: por qué se bloqueó, cuándo, y qué regla aplicó

### Pro Sprint C — Enterprise polish (v1 product maturity)
- [ ] UX de control center: crear/editar perfiles y sesiones
- [ ] Modo "Do Not Disturb Focus" integrado en sesión
- [ ] Failsafe UX: bypass temporal con motivo (logged)
- [ ] Telemetría local de efectividad (sin cloud en v1)
- [ ] E2E tests para flujo start → enforce → complete

## Phase 3 — Habit Intelligence (Weeks 5–6)

### Week 5 — Focus/Drift/Fragmentation engine
- [ ] Compute Focus score (sustained blocks ≥15 min)
- [ ] Compute Drift score (distraction domains)
- [ ] Compute Fragmentation index (context switches/hr)
- [ ] Historical data: daily/weekly aggregates
- [ ] Personal baseline (rolling 2-week average)

### Week 6 — Insights + Beta
- [ ] Weekly narrative summary (plain language, not just numbers)
- [x] Firefox/Zen extension (port of Chromium extension)
- [ ] Landing page v1 (hero, features, privacy, waitlist)
- [ ] Onboarding flow (install extension → grant permissions → first insight)
- [ ] Private beta with 20–50 users

---

## Phase 4 — Intelligence Layer (Months 2–3)

- [ ] Adaptive focus session suggestions (based on personal patterns)
- [ ] Goal setting + progress tracking
- [ ] Soft blocking (nudges when drifting)
- [ ] Chrome Web Store + Firefox Add-ons submission
- [ ] Automated weekly email/notification digest
- [ ] Safari extension (app extension, macOS-only)

---

## Phase 5 — Platform C (Months 3–6)

- [ ] AI-powered weekly coaching summary
- [ ] Experiment tracking ("Did blocking Twitter improve my focus blocks?")
- [ ] Context tagging (project/client per time block)
- [ ] Data export (JSON, CSV, Obsidian)
- [ ] Subscription + paywall (Stripe integration)
- [ ] App Store submission (macOS)

---

## Not in Scope (v1)

- ❌ Cloud sync or multi-device (v1 is local-first only)
- ❌ Team features
- ❌ Windows / Linux
- ❌ iOS app
- ❌ AI coaching (before habits engine is proven)

---

## Decision Gates

| Gate | Criteria | Action |
|---|---|---|
| After Week 2 | Extension works reliably on 3+ Chromium browsers | Continue or fix before Week 3 |
| After Week 4 | 10 internal users using it daily | Proceed to Phase 3 |
| After Week 6 | 20+ beta users, ≥60% weekly retention | Launch Phase 4 |
| After Month 3 | Willingness to pay confirmed (surveys + interviews) | Build paywall |
