import test from 'node:test'
import assert from 'node:assert/strict'

import {
  DEFAULT_TRANSPORT_CONFIG,
  mergeTransportConfig,
} from '../dist/config.js'
import {
  createTransportHealth,
  noteTransportFailure,
  pickTransportOrder,
} from '../dist/transport-policy.js'

test('mergeTransportConfig applies storage overrides', () => {
  const config = mergeTransportConfig({
    nativeHostName: 'com.example.tivra',
    fallbackEndpoint: 'http://localhost:4242/events',
    preferHttpFallback: true,
  })

  assert.equal(config.nativeHostName, 'com.example.tivra')
  assert.equal(config.fallbackEndpoint, 'http://localhost:4242/events')
  assert.equal(config.preferHttpFallback, true)
})

test('pickTransportOrder prefers native by default', () => {
  const order = pickTransportOrder(DEFAULT_TRANSPORT_CONFIG, createTransportHealth(), 1_000)
  assert.deepEqual(order, ['native', 'http'])
})

test('pickTransportOrder respects http preference', () => {
  const order = pickTransportOrder(
    mergeTransportConfig({ preferHttpFallback: true }),
    createTransportHealth(),
    1_000,
  )

  assert.deepEqual(order, ['http', 'native'])
})

test('noteTransportFailure temporarily blocks the failed transport', () => {
  const health = createTransportHealth()

  noteTransportFailure(health, 'native', 1_000, DEFAULT_TRANSPORT_CONFIG)
  assert.deepEqual(pickTransportOrder(DEFAULT_TRANSPORT_CONFIG, health, 2_000), ['http'])

  noteTransportFailure(health, 'http', 2_000, DEFAULT_TRANSPORT_CONFIG)
  assert.deepEqual(pickTransportOrder(DEFAULT_TRANSPORT_CONFIG, health, 2_100), [])
})
