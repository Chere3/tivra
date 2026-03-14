type ConnectionState = 'connected' | 'offline' | 'unknown'

type Snapshot = {
  state: ConnectionState
  transport: string
  eventType: string
  updatedAt: number | null
  error: string | null
}

const root = document.getElementById('app')

function webext(): typeof browser {
  return (globalThis.browser ?? (globalThis as typeof globalThis & { chrome: typeof browser }).chrome) as typeof browser
}

async function storageGet(keys: string[]): Promise<Record<string, unknown>> {
  const result = await webext().storage.local.get(keys)
  return result as Record<string, unknown>
}

function onStorageChanged(listener: () => void): void {
  webext().storage.onChanged.addListener((_changes, area) => {
    if (area === 'local') {
      listener()
    }
  })
}

function relativeTime(ts: number | null): string {
  if (!ts) return '—'
  const diff = Date.now() - ts
  if (diff < 5_000) return 'just now'
  if (diff < 60_000) return `${Math.floor(diff / 1000)}s ago`
  if (diff < 3_600_000) return `${Math.floor(diff / 60_000)}m ago`
  return `${Math.floor(diff / 3_600_000)}h ago`
}

function badgeFor(state: ConnectionState): { label: string; className: string } {
  if (state === 'connected') return { label: 'Connected', className: 'ok' }
  if (state === 'offline') return { label: 'Disconnected', className: 'bad' }
  return { label: 'Waiting', className: 'idle' }
}

async function readSnapshot(): Promise<Snapshot> {
  const raw = await storageGet([
    'tivraConnectionState',
    'tivraLastTransport',
    'tivraLastEventType',
    'tivraLastUpdatedAt',
    'tivraLastError',
  ])

  const state =
    raw.tivraConnectionState === 'connected' || raw.tivraConnectionState === 'offline'
      ? (raw.tivraConnectionState as ConnectionState)
      : 'unknown'

  return {
    state,
    transport: typeof raw.tivraLastTransport === 'string' ? raw.tivraLastTransport : '—',
    eventType: typeof raw.tivraLastEventType === 'string' ? raw.tivraLastEventType : '—',
    updatedAt: typeof raw.tivraLastUpdatedAt === 'number' ? raw.tivraLastUpdatedAt : null,
    error: typeof raw.tivraLastError === 'string' ? raw.tivraLastError : null,
  }
}

async function render(): Promise<void> {
  if (!root) return
  const snapshot = await readSnapshot()
  const badge = badgeFor(snapshot.state)

  root.innerHTML = `
    <div class="card">
      <div class="header">
        <div class="title">Tivra Link</div>
        <div class="pill ${badge.className}">${badge.label}</div>
      </div>
      <div class="rows">
        <div class="row"><span>Transport</span><strong>${snapshot.transport}</strong></div>
        <div class="row"><span>Last event</span><strong>${snapshot.eventType}</strong></div>
        <div class="row"><span>Updated</span><strong>${relativeTime(snapshot.updatedAt)}</strong></div>
      </div>
      ${snapshot.error ? `<div class="error">${snapshot.error}</div>` : ''}
    </div>
  `
}

void render()
onStorageChanged(() => {
  void render()
})
