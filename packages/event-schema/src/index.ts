import { z } from 'zod'

// ─── TypeScript interfaces ────────────────────────────────────────────────────

export interface TabPayload {
  domain: string
  title: string
  tabId: string
  windowId: string
  url: string
}

export interface IdlePayload {
  idleTimeSeconds: number
}

export interface HeartbeatPayload {
  domain: string
  tabId: string
  durationMs: number
}

export type EventType =
  | 'tab_active'
  | 'tab_blur'
  | 'window_blur'
  | 'idle_start'
  | 'idle_end'
  | 'heartbeat'

export type EventSource = 'chromium' | 'firefox' | 'safari' | 'macos'

export interface TivraEvent {
  type: EventType
  ts: number
  source: EventSource
  payload: TabPayload | IdlePayload | HeartbeatPayload
}

// ─── Zod schemas ─────────────────────────────────────────────────────────────

export const TabPayloadSchema = z.object({
  domain: z.string().min(1),
  title: z.string(),
  tabId: z.string(),
  windowId: z.string(),
  url: z.string(),
})

export const IdlePayloadSchema = z.object({
  idleTimeSeconds: z.number().nonnegative(),
})

export const HeartbeatPayloadSchema = z.object({
  domain: z.string().min(1),
  tabId: z.string(),
  durationMs: z.number().nonnegative(),
})

export const EventTypeSchema = z.enum([
  'tab_active',
  'tab_blur',
  'window_blur',
  'idle_start',
  'idle_end',
  'heartbeat',
])

export const EventSourceSchema = z.enum([
  'chromium',
  'firefox',
  'safari',
  'macos',
])

export const TivraEventSchema = z.object({
  type: EventTypeSchema,
  ts: z.number().int().positive(),
  source: EventSourceSchema,
  payload: z.union([TabPayloadSchema, IdlePayloadSchema, HeartbeatPayloadSchema]),
})

export type TivraEventInput = z.input<typeof TivraEventSchema>
