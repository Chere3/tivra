import type {
  HeartbeatPayload,
  PrivacyConfig,
  IdlePayload,
  TabPayload,
  TabSnapshot,
  TivraEvent,
} from './types.js'
import { DEFAULT_PRIVACY_CONFIG } from './config.js'

interface BrowserTabLike {
  id?: number
  windowId?: number
  title?: string
  url?: string
}

function now(): number {
  return Date.now()
}

function sanitizeUrl(rawUrl: string, minimizePayload: boolean): string {
  try {
    const url = new URL(rawUrl)
    if (url.protocol !== 'http:' && url.protocol !== 'https:') {
      return rawUrl
    }
    url.search = ''
    url.hash = ''
    if (minimizePayload) {
      url.pathname = '/'
    }
    return url.toString()
  } catch {
    return rawUrl
  }
}

function parseDomain(rawUrl: string): string {
  try {
    const url = new URL(rawUrl)
    if (url.protocol !== 'http:' && url.protocol !== 'https:') {
      return ''
    }

    return url.hostname
  } catch {
    return ''
  }
}

export function toTabSnapshot(
  tab: BrowserTabLike,
  privacyConfig: PrivacyConfig = DEFAULT_PRIVACY_CONFIG,
): TabSnapshot | null {
  if (typeof tab.id !== 'number' || typeof tab.windowId !== 'number' || !tab.url) {
    return null
  }

  const domain = parseDomain(tab.url)
  if (!domain) {
    return null
  }

  return {
    domain,
    title: privacyConfig.minimizePayload ? '' : tab.title ?? '',
    tabId: String(tab.id),
    windowId: String(tab.windowId),
    url: sanitizeUrl(tab.url, privacyConfig.minimizePayload),
  }
}

function createEvent<TPayload>(
  type: TivraEvent<TPayload>['type'],
  payload: TPayload,
): TivraEvent<TPayload> {
  return {
    type,
    ts: now(),
    source: 'firefox',
    payload,
  }
}

export function makeTabEvent(
  type: 'tab_active' | 'tab_blur' | 'window_blur',
  tab: TabSnapshot,
): TivraEvent<TabPayload> {
  return createEvent(type, {
    domain: tab.domain,
    title: tab.title,
    tabId: tab.tabId,
    windowId: tab.windowId,
    url: tab.url,
  })
}

export function makeIdleEvent(
  type: 'idle_start' | 'idle_end',
  idleTimeSeconds: number,
): TivraEvent<IdlePayload> {
  return createEvent(type, { idleTimeSeconds })
}

export function makeHeartbeatEvent(
  tab: TabSnapshot,
  durationMs: number,
): TivraEvent<HeartbeatPayload> {
  return createEvent('heartbeat', {
    domain: tab.domain,
    tabId: tab.tabId,
    durationMs,
  })
}
