declare namespace chrome {
  namespace storage {
    interface StorageArea {
      get(
        keys?: string | string[] | Record<string, unknown> | null,
      ): Promise<Record<string, unknown>>
      set(items: Record<string, unknown>): Promise<void>
      remove(keys: string | string[]): Promise<void>
    }

    const local: StorageArea
  }

  namespace runtime {
    interface LastError {
      message?: string
    }

    const lastError: LastError | undefined

    interface InstalledDetails {
      reason: string
    }

    interface MessageSender {
      id?: string
    }

    interface Event<TCallback extends (...args: never[]) => void> {
      addListener(callback: TCallback): void
    }

    const onInstalled: Event<(details: InstalledDetails) => void>
    const onStartup: Event<() => void>

    function sendNativeMessage(
      application: string,
      message: unknown,
      responseCallback: (response: any) => void,
    ): void
  }

  namespace tabs {
    interface Tab {
      id?: number
      windowId: number
      active?: boolean
      title?: string
      url?: string
      status?: 'loading' | 'complete'
    }

    interface TabActiveInfo {
      tabId: number
      windowId: number
    }

    interface TabChangeInfo {
      status?: 'loading' | 'complete'
      title?: string
      url?: string
    }

    interface QueryInfo {
      active?: boolean
      lastFocusedWindow?: boolean
      windowId?: number
    }

    interface Event<TCallback extends (...args: never[]) => void> {
      addListener(callback: TCallback): void
    }

    function query(queryInfo: QueryInfo): Promise<Tab[]>

    const onActivated: Event<(activeInfo: TabActiveInfo) => void>
    const onUpdated: Event<(tabId: number, changeInfo: TabChangeInfo, tab: Tab) => void>
    const onRemoved: Event<(tabId: number, removeInfo: { windowId: number }) => void>
  }

  namespace windows {
    const WINDOW_ID_NONE: number

    interface Window {
      id?: number
      focused: boolean
    }

    interface Event<TCallback extends (...args: never[]) => void> {
      addListener(callback: TCallback): void
    }

    function getLastFocused(): Promise<Window>

    const onFocusChanged: Event<(windowId: number) => void>
  }

  namespace idle {
    type IdleState = 'active' | 'idle' | 'locked'

    interface Event<TCallback extends (...args: never[]) => void> {
      addListener(callback: TCallback): void
    }

    function queryState(detectionIntervalInSeconds: number): Promise<IdleState>
    function setDetectionInterval(intervalInSeconds: number): void

    const onStateChanged: Event<(newState: IdleState) => void>
  }
}
