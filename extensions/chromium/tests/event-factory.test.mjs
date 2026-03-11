import test from 'node:test'
import assert from 'node:assert/strict'

import {
  makeHeartbeatEvent,
  makeIdleEvent,
  makeTabEvent,
  toTabSnapshot,
} from '../dist/event-factory.js'

test('toTabSnapshot returns normalized tab metadata', () => {
  const snapshot = toTabSnapshot({
    id: 42,
    windowId: 7,
    title: 'Inbox',
    url: 'https://mail.google.com/mail/u/0/?hl=en#inbox',
  })

  assert.deepEqual(snapshot, {
    domain: 'mail.google.com',
    title: '',
    tabId: '42',
    windowId: '7',
    url: 'https://mail.google.com/',
  })
})

test('toTabSnapshot preserves path but strips query and fragment when minimization is disabled', () => {
  const snapshot = toTabSnapshot(
    {
      id: 7,
      windowId: 4,
      title: 'Inbox',
      url: 'https://mail.google.com/mail/u/0/?hl=en#inbox',
    },
    { minimizePayload: false },
  )

  assert.deepEqual(snapshot, {
    domain: 'mail.google.com',
    title: 'Inbox',
    tabId: '7',
    windowId: '4',
    url: 'https://mail.google.com/mail/u/0/',
  })
})

test('toTabSnapshot rejects tabs without a parseable URL', () => {
  const snapshot = toTabSnapshot({
    id: 42,
    windowId: 7,
    title: 'Extensions',
    url: 'chrome://extensions',
  })

  assert.equal(snapshot, null)
})

test('makeTabEvent preserves the shared TabPayload shape', () => {
  const event = makeTabEvent('tab_active', {
    domain: 'github.com',
    title: 'PRs',
    tabId: '12',
    windowId: '5',
    url: 'https://github.com/pulls',
  })

  assert.equal(event.type, 'tab_active')
  assert.equal(event.source, 'chromium')
  assert.deepEqual(event.payload, {
    domain: 'github.com',
    title: 'PRs',
    tabId: '12',
    windowId: '5',
    url: 'https://github.com/pulls',
  })
  assert.equal(typeof event.ts, 'number')
})

test('makeIdleEvent and makeHeartbeatEvent preserve payload shape', () => {
  const idleEvent = makeIdleEvent('idle_start', 60)
  const heartbeatEvent = makeHeartbeatEvent(
    {
      domain: 'openai.com',
      title: 'ChatGPT',
      tabId: '4',
      windowId: '9',
      url: 'https://openai.com/chatgpt',
    },
    10_000,
  )

  assert.deepEqual(idleEvent.payload, { idleTimeSeconds: 60 })
  assert.deepEqual(heartbeatEvent.payload, {
    domain: 'openai.com',
    tabId: '4',
    durationMs: 10_000,
  })
})
