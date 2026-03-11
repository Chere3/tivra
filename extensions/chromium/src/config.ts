export const DEFAULT_NATIVE_HOST_NAME = 'com.tivra.host'
export const DEFAULT_FALLBACK_ENDPOINT = 'http://127.0.0.1:4242/events'
export const DEFAULT_IDLE_DETECTION_SECONDS = 60
export const HEARTBEAT_INTERVAL_MS = 10_000
export const CONFIG_CACHE_TTL_MS = 5_000

export interface TransportConfig {
  nativeHostName: string
  fallbackEndpoint: string
  preferHttpFallback: boolean
  retryDelaysMs: number[]
  nativeFailureCooldownMs: number
  httpFailureCooldownMs: number
}

export const DEFAULT_TRANSPORT_CONFIG: TransportConfig = {
  nativeHostName: DEFAULT_NATIVE_HOST_NAME,
  fallbackEndpoint: DEFAULT_FALLBACK_ENDPOINT,
  preferHttpFallback: false,
  retryDelaysMs: [500, 1_500],
  nativeFailureCooldownMs: 15_000,
  httpFailureCooldownMs: 5_000,
}

export interface StoredTransportOverrides {
  nativeHostName?: string
  fallbackEndpoint?: string
  preferHttpFallback?: boolean
}

export function mergeTransportConfig(
  overrides: StoredTransportOverrides = {},
): TransportConfig {
  return {
    ...DEFAULT_TRANSPORT_CONFIG,
    nativeHostName: overrides.nativeHostName ?? DEFAULT_TRANSPORT_CONFIG.nativeHostName,
    fallbackEndpoint: overrides.fallbackEndpoint ?? DEFAULT_TRANSPORT_CONFIG.fallbackEndpoint,
    preferHttpFallback:
      overrides.preferHttpFallback ?? DEFAULT_TRANSPORT_CONFIG.preferHttpFallback,
  }
}
