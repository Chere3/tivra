type StorageItems = Record<string, unknown>

interface RuntimeLike {
  sendNativeMessage?: ((hostName: string, message: unknown) => Promise<unknown>) | ((hostName: string, message: unknown, callback: (response?: unknown) => void) => void)
  lastError?: { message?: string }
  onInstalled: { addListener(callback: () => void): void }
  onStartup?: { addListener(callback: () => void): void }
}

interface StorageAreaLike {
  get(keys?: string[] | string | Record<string, unknown> | null): Promise<StorageItems> | void
  set(items: StorageItems): Promise<void> | void
  remove(keys: string[] | string): Promise<void> | void
}

interface TabsLike {
  query(queryInfo: Record<string, unknown>): Promise<unknown[]> | void
  onActivated: { addListener(callback: (activeInfo: { windowId: number }) => void): void }
  onUpdated: { addListener(callback: (tabId: number, changeInfo: Record<string, unknown>, tab: unknown) => void): void }
  onRemoved: { addListener(callback: (tabId: number) => void): void }
}

interface WindowsLike {
  WINDOW_ID_NONE?: number
  getLastFocused(): Promise<{ id?: number; focused?: boolean }> | void
  onFocusChanged: { addListener(callback: (windowId: number) => void): void }
}

interface IdleLike {
  setDetectionInterval(seconds: number): void
  queryState(seconds: number): Promise<'active' | 'idle' | 'locked'> | void
  onStateChanged: { addListener(callback: (state: 'active' | 'idle' | 'locked') => void): void }
}

interface WebExtensionLike {
  browser?: WebExtensionLike
  chrome?: WebExtensionLike
  runtime: RuntimeLike
  storage: { local: StorageAreaLike }
  tabs: TabsLike
  windows: WindowsLike
  idle: IdleLike
}

function requireWebext(): WebExtensionLike {
  const webext = (globalThis.browser ?? globalThis.chrome) as WebExtensionLike | undefined
  if (!webext) {
    throw new Error('WebExtension runtime not available')
  }

  return webext
}

function isPromise<T>(value: Promise<T> | void): value is Promise<T> {
  return Boolean(value) && typeof (value as Promise<T>).then === 'function'
}

export const runtime = new Proxy({} as RuntimeLike, {
  get(_target, property) {
    return Reflect.get(requireWebext().runtime as object, property)
  },
})

export const tabs = new Proxy({} as TabsLike, {
  get(_target, property) {
    return Reflect.get(requireWebext().tabs as object, property)
  },
})

export const windows = new Proxy({} as WindowsLike, {
  get(_target, property) {
    return Reflect.get(requireWebext().windows as object, property)
  },
})

export const idle = new Proxy({} as IdleLike, {
  get(_target, property) {
    return Reflect.get(requireWebext().idle as object, property)
  },
})

export async function storageLocalGet(
  keys?: string[] | string | Record<string, unknown> | null,
): Promise<StorageItems> {
  const webext = requireWebext()
  const result = webext.storage.local.get(keys)
  if (isPromise(result)) {
    return result
  }

  return new Promise((resolve, reject) => {
    ;(webext.storage.local.get as (input: typeof keys, callback: (items: StorageItems) => void) => void)(
      keys,
      items => {
        const runtimeError = runtime.lastError
        if (runtimeError) {
          reject(new Error(runtimeError.message ?? 'storage.local.get failed'))
          return
        }

        resolve(items)
      },
    )
  })
}

export async function storageLocalSet(items: StorageItems): Promise<void> {
  const webext = requireWebext()
  const result = webext.storage.local.set(items)
  if (isPromise(result)) {
    await result
    return
  }

  await new Promise<void>((resolve, reject) => {
    ;(webext.storage.local.set as (nextItems: StorageItems, callback: () => void) => void)(
      items,
      () => {
        const runtimeError = runtime.lastError
        if (runtimeError) {
          reject(new Error(runtimeError.message ?? 'storage.local.set failed'))
          return
        }

        resolve()
      },
    )
  })
}

export async function storageLocalRemove(keys: string[] | string): Promise<void> {
  const webext = requireWebext()
  const result = webext.storage.local.remove(keys)
  if (isPromise(result)) {
    await result
    return
  }

  await new Promise<void>((resolve, reject) => {
    ;(webext.storage.local.remove as (nextKeys: string[] | string, callback: () => void) => void)(
      keys,
      () => {
        const runtimeError = runtime.lastError
        if (runtimeError) {
          reject(new Error(runtimeError.message ?? 'storage.local.remove failed'))
          return
        }

        resolve()
      },
    )
  })
}

export async function sendNativeMessage(hostName: string, message: unknown): Promise<unknown> {
  const runtime = requireWebext().runtime
  if (typeof runtime.sendNativeMessage !== 'function') {
    throw new Error('Native messaging API unavailable')
  }

  const result = runtime.sendNativeMessage(hostName, message)
  if (isPromise(result)) {
    return result
  }

  return new Promise((resolve, reject) => {
    ;(runtime.sendNativeMessage as (
      nextHostName: string,
      nextMessage: unknown,
      callback: (response?: unknown) => void,
    ) => void)(hostName, message, response => {
      const runtimeError = runtime.lastError
      if (runtimeError) {
        reject(new Error(runtimeError.message ?? 'Native messaging failed'))
        return
      }

      resolve(response)
    })
  })
}

export async function queryTabs(queryInfo: Record<string, unknown>): Promise<unknown[]> {
  const tabs = requireWebext().tabs
  const runtime = requireWebext().runtime
  const result = tabs.query(queryInfo)
  if (isPromise(result)) {
    return result
  }

  return new Promise((resolve, reject) => {
    ;(tabs.query as (nextQueryInfo: Record<string, unknown>, callback: (items: unknown[]) => void) => void)(
      queryInfo,
      items => {
        const runtimeError = runtime.lastError
        if (runtimeError) {
          reject(new Error(runtimeError.message ?? 'tabs.query failed'))
          return
        }

        resolve(items)
      },
    )
  })
}

export async function getLastFocusedWindow(): Promise<{ id?: number; focused?: boolean }> {
  const windows = requireWebext().windows
  const runtime = requireWebext().runtime
  const result = windows.getLastFocused()
  if (isPromise(result)) {
    return result
  }

  return new Promise((resolve, reject) => {
    ;(windows.getLastFocused as (callback: (window: { id?: number; focused?: boolean }) => void) => void)(
      window => {
        const runtimeError = runtime.lastError
        if (runtimeError) {
          reject(new Error(runtimeError.message ?? 'windows.getLastFocused failed'))
          return
        }

        resolve(window)
      },
    )
  })
}

export async function queryIdleState(seconds: number): Promise<'active' | 'idle' | 'locked'> {
  const idle = requireWebext().idle
  const runtime = requireWebext().runtime
  const result = idle.queryState(seconds)
  if (isPromise(result)) {
    return result
  }

  return new Promise((resolve, reject) => {
    ;(idle.queryState as (nextSeconds: number, callback: (state: 'active' | 'idle' | 'locked') => void) => void)(
      seconds,
      state => {
        const runtimeError = runtime.lastError
        if (runtimeError) {
          reject(new Error(runtimeError.message ?? 'idle.queryState failed'))
          return
        }

        resolve(state)
      },
    )
  })
}

export function getWindowIdNone(): number {
  const windows = requireWebext().windows
  return typeof windows.WINDOW_ID_NONE === 'number' ? windows.WINDOW_ID_NONE : -1
}
