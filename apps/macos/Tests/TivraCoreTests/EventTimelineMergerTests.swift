import XCTest
@testable import TivraCore

final class EventTimelineMergerTests: XCTestCase {
    func testMergePrefersBrowserEntriesInsideBrowserAppIntervals() throws {
        let chrome = AppActivityPayload(
            bundleIdentifier: "com.google.Chrome",
            localizedName: "Google Chrome",
            processIdentifier: 101
        )
        let slack = AppActivityPayload(
            bundleIdentifier: "com.tinyspeck.slackmacgap",
            localizedName: "Slack",
            processIdentifier: 202
        )
        let tab = TabPayload(
            domain: "openai.com",
            title: "OpenAI",
            tabId: "tab-1",
            windowId: "window-1",
            url: "https://openai.com"
        )

        let events = try [
            TivraEvent(type: .appActive, ts: 1_000, source: .macos, payload: chrome),
            TivraEvent(type: .tabActive, ts: 2_000, source: .chromium, payload: tab),
            TivraEvent(type: .heartbeat, ts: 12_000, source: .chromium, payload: HeartbeatPayload(domain: "openai.com", tabId: "tab-1", durationMs: 10_000)),
            TivraEvent(type: .appActive, ts: 15_000, source: .macos, payload: slack)
        ]

        let timeline = EventTimelineMerger().merge(events: events)

        XCTAssertEqual(
            timeline,
            [
                TimelineEntry(startTs: 1_000, endTs: 2_000, kind: .app(chrome)),
                TimelineEntry(startTs: 2_000, endTs: 15_000, kind: .browser(tab, .chromium))
            ]
        )
    }

    func testMergeSplitsActivityAroundIdleIntervals() throws {
        let chrome = AppActivityPayload(
            bundleIdentifier: "com.google.Chrome",
            localizedName: "Google Chrome",
            processIdentifier: 101
        )
        let tab = TabPayload(
            domain: "docs.example.com",
            title: "Document",
            tabId: "tab-42",
            windowId: "window-1",
            url: "https://docs.example.com"
        )

        let events = try [
            TivraEvent(type: .appActive, ts: 1_000, source: .macos, payload: chrome),
            TivraEvent(type: .tabActive, ts: 2_000, source: .chromium, payload: tab),
            TivraEvent(type: .idleStart, ts: 5_000, source: .macos, payload: IdlePayload(idleTimeSeconds: 60)),
            TivraEvent(type: .idleEnd, ts: 10_000, source: .macos, payload: IdlePayload(idleTimeSeconds: 0)),
            TivraEvent(type: .windowBlur, ts: 15_000, source: .chromium, payload: tab)
        ]

        let timeline = EventTimelineMerger().merge(events: events)

        XCTAssertEqual(
            timeline,
            [
                TimelineEntry(startTs: 1_000, endTs: 2_000, kind: .app(chrome)),
                TimelineEntry(startTs: 2_000, endTs: 5_000, kind: .browser(tab, .chromium)),
                TimelineEntry(startTs: 5_000, endTs: 10_000, kind: .idle),
                TimelineEntry(startTs: 10_000, endTs: 15_000, kind: .app(chrome))
            ]
        )
    }
}
