import {
  CONFIG_CACHE_TTL_MS,
  DEFAULT_TRANSPORT_CONFIG,
  mergeTransportConfig,
  readStoredTransportOverrides,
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

interface SigningSecretCache {
  value: string | null
}

function sleep(ms: number): Promise<void> {
  return new Promise(resolve => setTimeout(resolve, ms))
}

export class EventTransport {
  private configCache: ConfigCache = {
    value: DEFAULT_TRANSPORT_CONFIG,
    expiresAt: 0,
  }

  private readonly health: TransportHealth = createTransportHealth()
  private readonly encoder = new TextEncoder()
  private readonly signingSecretCache: SigningSecretCache = {
    value: null,
  }

  async send(event: TivraEvent): Promise<void> {
    const config = await this.getConfig()
    const order = pickTransportOrder(config, this.health, Date.now())
    this.log('info', `transport order: ${order.join(' -> ') || 'none available'}`)

    if (order.length === 0) {
      throw new Error('No transport available because both transports are in cooldown')
    }

    let lastError: unknown

    for (const kind of order) {
      try {
        await this.sendWithRetries(kind, event, config)
        await this.writeConnectionHealth({
          state: 'connected',
          transport: kind,
          eventType: event.type,
        })
        this.log('info', `transport used: ${kind}`)
        return
      } catch (error) {
        noteTransportFailure(this.health, kind, Date.now(), config)
        this.log(
          'warn',
          `transport failed: ${kind}; ${
            kind === 'native' ? 'falling back to localhost' : 'all transports exhausted'
          }`,
          error,
        )
        lastError = error
      }
    }

    const normalizedError =
      lastError instanceof Error ? lastError : new Error('Failed to send event')
    await this.writeConnectionHealth({
      state: 'offline',
      transport: null,
      eventType: event.type,
      error: normalizedError.message,
    })
    throw normalizedError
  }

  private async getConfig(): Promise<TransportConfig> {
    if (Date.now() < this.configCache.expiresAt) {
      return this.configCache.value
    }

    const config = mergeTransportConfig(await readStoredTransportOverrides())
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
        const waitTime = this.withJitter(delay, config.retryJitterMs)
        this.log('info', `retrying ${kind} transport in ${waitTime}ms`)
        await sleep(waitTime)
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
    const body = JSON.stringify(event)
    let response = await this.sendSignedLocalRequest(body, endpoint)

    if (response.status === 401 || response.status === 403) {
      this.log('warn', `localhost auth rejected request with HTTP ${response.status}; refreshing secret`)
      await this.clearLocalhostSigningSecret()
      response = await this.sendSignedLocalRequest(body, endpoint)
    }

    if (!response.ok) {
      throw new Error(`HTTP ${response.status}`)
    }
  }

  private async sendSignedLocalRequest(body: string, endpoint: string): Promise<Response> {
    const config = await this.getConfig()
    const secret = await this.getLocalhostSigningSecret(config)
    const timestamp = Math.floor(Date.now() / 1000).toString()
    const nonce = this.makeNonce()
    const signature = await this.signBody('POST', new URL(endpoint).pathname, timestamp, nonce, body, secret)

    return fetch(endpoint, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-tivra-timestamp': timestamp,
        'x-tivra-nonce': nonce,
        'x-tivra-signature': signature,
      },
      body,
    })
  }

  private async getLocalhostSigningSecret(config: TransportConfig): Promise<string> {
    if (this.signingSecretCache.value) {
      return this.signingSecretCache.value
    }

    const stored = await chrome.storage.local.get(['localhostSigningSecret'])
    if (typeof stored.localhostSigningSecret === 'string' && stored.localhostSigningSecret.length > 0) {
      this.signingSecretCache.value = stored.localhostSigningSecret
      return stored.localhostSigningSecret
    }

    const secret = await this.bootstrapLocalhostSigningSecret(config.bootstrapEndpoint)
    await chrome.storage.local.set({ localhostSigningSecret: secret })
    this.signingSecretCache.value = secret
    return secret
  }

  private async clearLocalhostSigningSecret(): Promise<void> {
    this.signingSecretCache.value = null
    await chrome.storage.local.remove(['localhostSigningSecret'])
  }

  private async bootstrapLocalhostSigningSecret(endpoint: string): Promise<string> {
    const response = await fetch(endpoint)

    if (!response.ok) {
      throw new Error(`Bootstrap failed with HTTP ${response.status}`)
    }

    const payload = await response.json()
    if (!payload || typeof payload.secret !== 'string' || payload.secret.length === 0) {
      throw new Error('Bootstrap response did not include a signing secret')
    }

    this.log('info', 'localhost signing secret bootstrapped from app')
    return payload.secret
  }

  private async signBody(
    method: string,
    path: string,
    timestamp: string,
    nonce: string,
    body: string,
    secret: string,
  ): Promise<string> {
    const payload = this.encoder.encode(`${method.toUpperCase()}\n${path}\n${timestamp}\n${nonce}\n${body}`)
    const key = await crypto.subtle.importKey(
      'raw',
      this.encoder.encode(secret),
      { name: 'HMAC', hash: 'SHA-256' },
      false,
      ['sign'],
    )
    const signature = await crypto.subtle.sign('HMAC', key, payload)
    return Array.from(new Uint8Array(signature))
      .map(byte => byte.toString(16).padStart(2, '0'))
      .join('')
  }

  private makeNonce(): string {
    if (typeof crypto.randomUUID === 'function') {
      return crypto.randomUUID()
    }

    const bytes = crypto.getRandomValues(new Uint8Array(16))
    return Array.from(bytes)
      .map(byte => byte.toString(16).padStart(2, '0'))
      .join('')
  }

  private withJitter(delay: number, jitterMs: number): number {
    if (jitterMs <= 0) {
      return delay
    }

    return delay + Math.floor(Math.random() * jitterMs)
  }

  private async writeConnectionHealth(input: {
    state: 'connected' | 'offline'
    transport: TransportKind | null
    eventType: TivraEvent['type']
    error?: string
  }): Promise<void> {
    const now = Date.now()
    await chrome.storage.local.set({
      tivraConnectionState: input.state,
      tivraLastTransport: input.transport,
      tivraLastEventType: input.eventType,
      tivraLastUpdatedAt: now,
      tivraLastSuccessAt: input.state === 'connected' ? now : null,
      tivraLastFailureAt: input.state === 'offline' ? now : null,
      tivraLastError: input.error ?? null,
    })
  }

  private log(level: 'info' | 'warn', message: string, error?: unknown): void {
    const formatted = `[Tivra] ${message}`
    if (level === 'warn') {
      console.warn(formatted, error)
      return
    }

    console.info(formatted, error)
  }
}
