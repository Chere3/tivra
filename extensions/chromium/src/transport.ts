import {
  CONFIG_CACHE_TTL_MS,
  DEFAULT_TRANSPORT_CONFIG,
  mergeTransportConfig,
  type StoredTransportOverrides,
  type TransportConfig,
} from './config.js'
import {
  createTransportHealth,
  noteTransportFailure,
  pickTransportOrder,
  type TransportHealth,
  type TransportKind,
} from './transport-policy.js'
import type { TivraEvent } from './types.js'

interface ConfigCache {
  value: TransportConfig
  expiresAt: number
}

function sleep(ms: number): Promise<void> {
  return new Promise(resolve => setTimeout(resolve, ms))
}

async function getStorageOverrides(): Promise<StoredTransportOverrides> {
  const result = await chrome.storage.local.get([
    'nativeHostName',
    'fallbackEndpoint',
    'preferHttpFallback',
  ])

  return {
    nativeHostName:
      typeof result.nativeHostName === 'string' ? result.nativeHostName : undefined,
    fallbackEndpoint:
      typeof result.fallbackEndpoint === 'string' ? result.fallbackEndpoint : undefined,
    preferHttpFallback:
      typeof result.preferHttpFallback === 'boolean'
        ? result.preferHttpFallback
        : undefined,
  }
}

export class EventTransport {
  private configCache: ConfigCache = {
    value: DEFAULT_TRANSPORT_CONFIG,
    expiresAt: 0,
  }

  private readonly health: TransportHealth = createTransportHealth()

  async send(event: TivraEvent): Promise<void> {
    const config = await this.getConfig()
    const order = pickTransportOrder(config, this.health, Date.now())

    if (order.length === 0) {
      throw new Error('No transport available because both transports are in cooldown')
    }

    let lastError: unknown

    for (const kind of order) {
      try {
        await this.sendWithRetries(kind, event, config)
        return
      } catch (error) {
        noteTransportFailure(this.health, kind, Date.now(), config)
        lastError = error
      }
    }

    throw lastError instanceof Error ? lastError : new Error('Failed to send event')
  }

  private async getConfig(): Promise<TransportConfig> {
    if (Date.now() < this.configCache.expiresAt) {
      return this.configCache.value
    }

    const config = mergeTransportConfig(await getStorageOverrides())
    this.configCache = {
      value: config,
      expiresAt: Date.now() + CONFIG_CACHE_TTL_MS,
    }

    return config
  }

  private async sendWithRetries(
    kind: TransportKind,
    event: TivraEvent,
    config: TransportConfig,
  ): Promise<void> {
    const delays = [0, ...config.retryDelaysMs]
    let lastError: unknown

    for (const delay of delays) {
      if (delay > 0) {
        await sleep(delay)
      }

      try {
        if (kind === 'native') {
          await this.sendNativeMessage(event, config.nativeHostName)
        } else {
          await this.sendHttp(event, config.fallbackEndpoint)
        }

        return
      } catch (error) {
        lastError = error
      }
    }

    throw lastError instanceof Error ? lastError : new Error(`Failed to send via ${kind}`)
  }

  private async sendNativeMessage(event: TivraEvent, hostName: string): Promise<void> {
    await new Promise<void>((resolve, reject) => {
      chrome.runtime.sendNativeMessage(hostName, event, response => {
        const runtimeError = chrome.runtime.lastError
        if (runtimeError) {
          reject(new Error(runtimeError.message))
          return
        }

        if (response && typeof response === 'object' && 'ok' in response && response.ok === false) {
          const message =
            typeof response.error === 'string' ? response.error : 'Native host rejected event'
          reject(new Error(message))
          return
        }

        resolve()
      })
    })
  }

  private async sendHttp(event: TivraEvent, endpoint: string): Promise<void> {
    const response = await fetch(endpoint, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
      },
      body: JSON.stringify(event),
    })

    if (!response.ok) {
      throw new Error(`HTTP ${response.status}`)
    }
  }
}
