import {
  CONFIG_CACHE_TTL_MS,
  DEFAULT_PRIVACY_CONFIG,
  DEFAULT_IDLE_DETECTION_SECONDS,
  HEARTBEAT_INTERVAL_MS,
  mergePrivacyConfig,
  readStoredTransportOverrides,
} from './config.js'
import {
  makeHeartbeatEvent,
  makeIdleEvent,
  makeTabEvent,
  toTabSnapshot,
} from './event-factory.js'
import { EventTransport } from './transport.js'
import type { BrowserState, PrivacyConfig, TabSnapshot } from './types.js'

const transport = new EventTransport()

const state: BrowserState = {
  activeTab: null,
  windowFocused: true,
  idleState: 'active',
}

let heartbeatTimer: ReturnType<typeof setTimeout> | null = null
let bootstrapping: Promise<void> | null = null
let idleStartedAtMs: number | null = null
let privacyConfigCache: {
  value: PrivacyConfig
  expiresAt: number
} = {
  value: DEFAULT_PRIVACY_CONFIG,
  expiresAt: 0,
}

function logError(context: string, error: unknown): void {
  console.error(`[Tivra] ${context}`, error)
}

async function emit(event: ReturnType<typeof makeIdleEvent> | ReturnType<typeof makeHeartbeatEvent> | ReturnType<typeof makeTabEvent>): Promise<void> {
  try {
    await transport.send(event)
  } catch (error) {
    logError(`transport failed for ${event.type}`, error)
  }
}

async function getPrivacyConfig(): Promise<PrivacyConfig> {
  if (Date.now() < privacyConfigCache.expiresAt) {
    return privacyConfigCache.value
  }

  const config = mergePrivacyConfig(await readStoredTransportOverrides())
  privacyConfigCache = {
    value: config,
    expiresAt: Date.now() + CONFIG_CACHE_TTL_MS,
  }
  return config
}

function isTrackingAllowed(): boolean {
  return state.windowFocused && state.idleState === 'active' && state.activeTab !== null
}

function stopHeartbeat(): void {
  if (heartbeatTimer !== null) {
    clearTimeout(heartbeatTimer)
    heartbeatTimer = null
  }
}

function scheduleHeartbeat(): void {
  stopHeartbeat()

  if (!isTrackingAllowed()) {
    return
  }

  heartbeatTimer = setTimeout(async () => {
    const activeTab = state.activeTab
    if (!activeTab || !isTrackingAllowed()) {
      stopHeartbeat()
      return
    }

    await emit(makeHeartbeatEvent(activeTab, HEARTBEAT_INTERVAL_MS))
    scheduleHeartbeat()
  }, HEARTBEAT_INTERVAL_MS)
}

function sameTab(a: TabSnapshot | null, b: TabSnapshot | null): boolean {
  return a?.tabId === b?.tabId && a?.windowId === b?.windowId && a?.url === b?.url
}

async function getCurrentActiveTab(windowId?: number): Promise<TabSnapshot | null> {
  const tabs = await chrome.tabs.query(
    windowId !== undefined
      ? { active: true, windowId }
      : { active: true, lastFocusedWindow: true },
  )

  return tabs.length > 0 ? toTabSnapshot(tabs[0], await getPrivacyConfig()) : null
}

async function activateTab(tab: TabSnapshot, forceEmit = false): Promise<void> {
  const previous = state.activeTab
  state.activeTab = tab

  if (!forceEmit && sameTab(previous, tab)) {
    scheduleHeartbeat()
    return
  }

  await emit(makeTabEvent('tab_active', tab))
  scheduleHeartbeat()
}

async function blurActiveTab(type: 'tab_blur' | 'window_blur'): Promise<void> {
  const activeTab = state.activeTab
  if (!activeTab) {
    stopHeartbeat()
    return
  }

  stopHeartbeat()
  await emit(makeTabEvent(type, activeTab))
}

async function handleTabActivated(activeInfo: chrome.tabs.TabActiveInfo): Promise<void> {
  const nextTab = await getCurrentActiveTab(activeInfo.windowId)
  if (!nextTab) {
    return
  }

  if (state.activeTab && state.activeTab.tabId !== nextTab.tabId) {
    await blurActiveTab('tab_blur')
  }

  if (state.windowFocused && state.idleState === 'active') {
    await activateTab(nextTab)
  } else {
    state.activeTab = nextTab
  }
}

async function handleWindowFocusChanged(windowId: number): Promise<void> {
  if (windowId === chrome.windows.WINDOW_ID_NONE) {
    state.windowFocused = false
    await blurActiveTab('window_blur')
    return
  }

  state.windowFocused = true
  const nextTab = await getCurrentActiveTab(windowId)
  if (!nextTab) {
    return
  }

  if (state.idleState === 'active') {
    await activateTab(nextTab, true)
  } else {
    state.activeTab = nextTab
  }
}

async function handleTabUpdated(
  tabId: number,
  changeInfo: chrome.tabs.TabChangeInfo,
  tab: chrome.tabs.Tab,
): Promise<void> {
  if (tabId !== Number(state.activeTab?.tabId)) {
    return
  }

  if (!changeInfo.url && !changeInfo.title && changeInfo.status !== 'complete') {
    return
  }

  const privacyConfig = await getPrivacyConfig()
  const nextSnapshot = toTabSnapshot(tab, privacyConfig)
  if (!nextSnapshot) {
    return
  }

  if (state.windowFocused && state.idleState === 'active') {
    await activateTab(nextSnapshot)
  } else {
    state.activeTab = nextSnapshot
  }
}

async function handleTabRemoved(tabId: number): Promise<void> {
  if (tabId !== Number(state.activeTab?.tabId)) {
    return
  }

  await blurActiveTab('tab_blur')
  state.activeTab = await getCurrentActiveTab()
}

async function handleIdleStateChanged(nextState: chrome.idle.IdleState): Promise<void> {
  if (nextState === state.idleState) {
    return
  }

  const previous = state.idleState
  state.idleState = nextState

  if (nextState === 'active' && (previous === 'idle' || previous === 'locked')) {
    const idleDurationSeconds = idleStartedAtMs
      ? Math.max(0, Math.floor((Date.now() - idleStartedAtMs) / 1_000))
      : 0
    idleStartedAtMs = null
    await emit(makeIdleEvent('idle_end', idleDurationSeconds))

    if (state.windowFocused) {
      const currentTab = await getCurrentActiveTab()
      if (currentTab) {
        await activateTab(currentTab, true)
      }
    }

    return
  }

  if ((nextState === 'idle' || nextState === 'locked') && previous === 'active') {
    idleStartedAtMs = Date.now()
    stopHeartbeat()
    await emit(makeIdleEvent('idle_start', DEFAULT_IDLE_DETECTION_SECONDS))
  }
}

async function bootstrap(): Promise<void> {
  chrome.idle.setDetectionInterval(DEFAULT_IDLE_DETECTION_SECONDS)
  state.idleState = await chrome.idle.queryState(DEFAULT_IDLE_DETECTION_SECONDS)

  const currentWindow = await chrome.windows.getLastFocused()
  state.windowFocused = currentWindow.focused
  state.activeTab = await getCurrentActiveTab(currentWindow.id)

  if (state.windowFocused && state.idleState === 'active' && state.activeTab) {
    await activateTab(state.activeTab, true)
  }
}

function ensureBootstrap(): Promise<void> {
  if (!bootstrapping) {
    bootstrapping = bootstrap().finally(() => {
      bootstrapping = null
    })
  }

  return bootstrapping
}

chrome.runtime.onInstalled.addListener(() => {
  void ensureBootstrap()
})

chrome.runtime.onStartup.addListener(() => {
  void ensureBootstrap()
})

chrome.tabs.onActivated.addListener(activeInfo => {
  void handleTabActivated(activeInfo)
})

chrome.tabs.onUpdated.addListener((tabId, changeInfo, tab) => {
  void handleTabUpdated(tabId, changeInfo, tab)
})

chrome.tabs.onRemoved.addListener(tabId => {
  void handleTabRemoved(tabId)
})

chrome.windows.onFocusChanged.addListener(windowId => {
  void handleWindowFocusChanged(windowId)
})

chrome.idle.onStateChanged.addListener(nextState => {
  void handleIdleStateChanged(nextState)
})

void ensureBootstrap()
