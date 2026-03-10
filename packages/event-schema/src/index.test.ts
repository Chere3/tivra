import { describe, it, expect } from 'vitest'
import {
  TivraEventSchema,
  TabPayloadSchema,
  IdlePayloadSchema,
  HeartbeatPayloadSchema,
  EventTypeSchema,
  EventSourceSchema,
} from './index.js'

const validTabEvent = {
  type: 'tab_active' as const,
  ts: 1700000000000,
  source: 'chromium' as const,
  payload: {
    domain: 'github.com',
    title: 'GitHub',
    tabId: 'tab-1',
    windowId: 'win-1',
    url: 'github.com/explore',
  },
}

const validIdleEvent = {
  type: 'idle_start' as const,
  ts: 1700000001000,
  source: 'macos' as const,
  payload: { idleTimeSeconds: 30 },
}

const validHeartbeatEvent = {
  type: 'heartbeat' as const,
  ts: 1700000002000,
  source: 'firefox' as const,
  payload: { domain: 'notion.so', tabId: 'tab-2', durationMs: 10000 },
}

// ─── TivraEventSchema ─────────────────────────────────────────────────────────

describe('TivraEventSchema', () => {
  it('accepts a valid tab_active event', () => {
    expect(() => TivraEventSchema.parse(validTabEvent)).not.toThrow()
  })

  it('accepts a valid idle_start event', () => {
    expect(() => TivraEventSchema.parse(validIdleEvent)).not.toThrow()
  })

  it('accepts a valid heartbeat event', () => {
    expect(() => TivraEventSchema.parse(validHeartbeatEvent)).not.toThrow()
  })

  it('rejects an unknown event type', () => {
    const bad = { ...validTabEvent, type: 'unknown_type' }
    expect(() => TivraEventSchema.parse(bad)).toThrow()
  })

  it('rejects an unknown source', () => {
    const bad = { ...validTabEvent, source: 'opera' }
    expect(() => TivraEventSchema.parse(bad)).toThrow()
  })

  it('rejects a negative timestamp', () => {
    const bad = { ...validTabEvent, ts: -1 }
    expect(() => TivraEventSchema.parse(bad)).toThrow()
  })

  it('rejects a non-integer timestamp', () => {
    const bad = { ...validTabEvent, ts: 1.5 }
    expect(() => TivraEventSchema.parse(bad)).toThrow()
  })

  it('rejects missing required fields', () => {
    const { type: _t, ...bad } = validTabEvent
    expect(() => TivraEventSchema.parse(bad)).toThrow()
  })
})

// ─── TabPayloadSchema ─────────────────────────────────────────────────────────

describe('TabPayloadSchema', () => {
  const validTab = validTabEvent.payload

  it('accepts a valid tab payload', () => {
    expect(() => TabPayloadSchema.parse(validTab)).not.toThrow()
  })

  it('rejects an empty domain', () => {
    expect(() => TabPayloadSchema.parse({ ...validTab, domain: '' })).toThrow()
  })

  it('rejects a missing tabId', () => {
    const { tabId: _id, ...bad } = validTab
    expect(() => TabPayloadSchema.parse(bad)).toThrow()
  })
})

// ─── IdlePayloadSchema ────────────────────────────────────────────────────────

describe('IdlePayloadSchema', () => {
  it('accepts zero idle seconds', () => {
    expect(() => IdlePayloadSchema.parse({ idleTimeSeconds: 0 })).not.toThrow()
  })

  it('rejects negative idle seconds', () => {
    expect(() => IdlePayloadSchema.parse({ idleTimeSeconds: -1 })).toThrow()
  })

  it('rejects a missing idleTimeSeconds', () => {
    expect(() => IdlePayloadSchema.parse({})).toThrow()
  })
})

// ─── HeartbeatPayloadSchema ───────────────────────────────────────────────────

describe('HeartbeatPayloadSchema', () => {
  const valid = validHeartbeatEvent.payload

  it('accepts a valid heartbeat payload', () => {
    expect(() => HeartbeatPayloadSchema.parse(valid)).not.toThrow()
  })

  it('rejects an empty domain', () => {
    expect(() => HeartbeatPayloadSchema.parse({ ...valid, domain: '' })).toThrow()
  })

  it('rejects negative durationMs', () => {
    expect(() => HeartbeatPayloadSchema.parse({ ...valid, durationMs: -100 })).toThrow()
  })
})

// ─── EventTypeSchema & EventSourceSchema ─────────────────────────────────────

describe('EventTypeSchema', () => {
  it('accepts all valid event types', () => {
    const types = ['tab_active', 'tab_blur', 'window_blur', 'idle_start', 'idle_end', 'heartbeat']
    types.forEach(t => expect(() => EventTypeSchema.parse(t)).not.toThrow())
  })

  it('rejects an invalid event type', () => {
    expect(() => EventTypeSchema.parse('focus_mode')).toThrow()
  })
})

describe('EventSourceSchema', () => {
  it('accepts all valid sources', () => {
    const sources = ['chromium', 'firefox', 'safari', 'macos']
    sources.forEach(s => expect(() => EventSourceSchema.parse(s)).not.toThrow())
  })

  it('rejects an invalid source', () => {
    expect(() => EventSourceSchema.parse('edge')).toThrow()
  })
})
