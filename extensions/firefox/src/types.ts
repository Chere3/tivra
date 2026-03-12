export type EventType =
  | 'tab_active'
  | 'tab_blur'
  | 'window_blur'
  | 'idle_start'
  | 'idle_end'
  | 'heartbeat'

export type EventSource = 'firefox'

export interface TabPayload {
  domain: string
  title: string
  tabId: string
  windowId: string
  url: string
}

export interface IdlePayload {
  idleTimeSeconds: number
}

export interface HeartbeatPayload {
  domain: string
  tabId: string
  durationMs: number
}

export interface TivraEvent<TPayload = TabPayload | IdlePayload | HeartbeatPayload> {
  type: EventType
  ts: number
  source: EventSource
  payload: TPayload
}

export interface TabSnapshot {
  domain: string
  title: string
  tabId: string
  windowId: string
  url: string
}

export type IdleState = 'active' | 'idle' | 'locked'

export interface BrowserState {
  activeTab: TabSnapshot | null
  windowFocused: boolean
  idleState: IdleState
}

export interface PrivacyConfig {
  minimizePayload: boolean
}
