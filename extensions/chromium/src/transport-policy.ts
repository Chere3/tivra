import type { TransportConfig } from './config.js'

export type TransportKind = 'native' | 'http'

export interface TransportHealth {
  nativeBlockedUntilTs: number
  httpBlockedUntilTs: number
}

export function createTransportHealth(): TransportHealth {
  return {
    nativeBlockedUntilTs: 0,
    httpBlockedUntilTs: 0,
  }
}

export function pickTransportOrder(
  config: TransportConfig,
  health: TransportHealth,
  now: number,
): TransportKind[] {
  const nativeReady = now >= health.nativeBlockedUntilTs
  const httpReady = now >= health.httpBlockedUntilTs
  const preferredOrder: TransportKind[] = config.preferHttpFallback
    ? ['http', 'native']
    : ['native', 'http']

  return preferredOrder.filter(kind => (kind === 'native' ? nativeReady : httpReady))
}

export function noteTransportFailure(
  health: TransportHealth,
  kind: TransportKind,
  now: number,
  config: TransportConfig,
): void {
  if (kind === 'native') {
    health.nativeBlockedUntilTs = now + config.nativeFailureCooldownMs
    return
  }

  health.httpBlockedUntilTs = now + config.httpFailureCooldownMs
}
