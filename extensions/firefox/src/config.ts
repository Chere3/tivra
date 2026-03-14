import { storageLocalGet } from './webext.js'

export const DEFAULT_NATIVE_HOST_NAME = 'com.tivra.host'
export const DEFAULT_FALLBACK_ENDPOINT = 'http://127.0.0.1:4242/events'
export const DEFAULT_BOOTSTRAP_ENDPOINT = 'http://127.0.0.1:4242/auth/bootstrap'
export const DEFAULT_IDLE_DETECTION_SECONDS = 60
export const HEARTBEAT_INTERVAL_MS = 10_000
export const CONFIG_CACHE_TTL_MS = 5_000
export const DEFAULT_MINIMIZE_PAYLOAD = true

export const STORED_CONFIG_KEYS = [
  'nativeHostName',
  'fallbackEndpoint',
  'bootstrapEndpoint',
  'preferHttpFallback',
  'minimizePayload',
] as const

export interface TransportConfig {
  nativeHostName: string
  fallbackEndpoint: string
  bootstrapEndpoint: string
  preferHttpFallback: boolean
  retryDelaysMs: number[]
  retryJitterMs: number
  nativeFailureCooldownMs: number
  httpFailureCooldownMs: number
}

export interface PrivacyConfig {
  minimizePayload: boolean
}

export const DEFAULT_TRANSPORT_CONFIG: TransportConfig = {
  nativeHostName: DEFAULT_NATIVE_HOST_NAME,
  fallbackEndpoint: DEFAULT_FALLBACK_ENDPOINT,
  bootstrapEndpoint: DEFAULT_BOOTSTRAP_ENDPOINT,
  preferHttpFallback: false,
  retryDelaysMs: [500, 1_500],
  retryJitterMs: 250,
  nativeFailureCooldownMs: 15_000,
  httpFailureCooldownMs: 5_000,
}

export const DEFAULT_PRIVACY_CONFIG: PrivacyConfig = {
  minimizePayload: DEFAULT_MINIMIZE_PAYLOAD,
}

export interface StoredTransportOverrides {
  nativeHostName?: string
  fallbackEndpoint?: string
  bootstrapEndpoint?: string
  preferHttpFallback?: boolean
  minimizePayload?: boolean
}

export async function readStoredTransportOverrides(): Promise<StoredTransportOverrides> {
  const result = await storageLocalGet([...STORED_CONFIG_KEYS])

  return {
    nativeHostName:
      typeof result.nativeHostName === 'string' ? result.nativeHostName : undefined,
    fallbackEndpoint:
      typeof result.fallbackEndpoint === 'string' ? result.fallbackEndpoint : undefined,
    bootstrapEndpoint:
      typeof result.bootstrapEndpoint === 'string' ? result.bootstrapEndpoint : undefined,
    preferHttpFallback:
      typeof result.preferHttpFallback === 'boolean'
        ? result.preferHttpFallback
        : undefined,
    minimizePayload:
      typeof result.minimizePayload === 'boolean' ? result.minimizePayload : undefined,
  }
}

export function mergeTransportConfig(
  overrides: StoredTransportOverrides = {},
): TransportConfig {
  return {
    ...DEFAULT_TRANSPORT_CONFIG,
    nativeHostName: overrides.nativeHostName ?? DEFAULT_TRANSPORT_CONFIG.nativeHostName,
    fallbackEndpoint: overrides.fallbackEndpoint ?? DEFAULT_TRANSPORT_CONFIG.fallbackEndpoint,
    bootstrapEndpoint:
      overrides.bootstrapEndpoint ?? DEFAULT_TRANSPORT_CONFIG.bootstrapEndpoint,
    preferHttpFallback:
      overrides.preferHttpFallback ?? DEFAULT_TRANSPORT_CONFIG.preferHttpFallback,
  }
}

export function mergePrivacyConfig(
  overrides: StoredTransportOverrides = {},
): PrivacyConfig {
  return {
    ...DEFAULT_PRIVACY_CONFIG,
    minimizePayload: overrides.minimizePayload ?? DEFAULT_PRIVACY_CONFIG.minimizePayload,
  }
}
