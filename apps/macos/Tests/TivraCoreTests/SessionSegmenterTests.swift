import XCTest
@testable import TivraCore

final class SessionSegmenterTests: XCTestCase {
    func testGapGreaterThanFiveMinutesStartsNewSession() {
        let entries = [
            TimelineEntry(startTs: 0, endTs: 60_000, kind: .idle),
            TimelineEntry(startTs: 361_000, endTs: 420_000, kind: .idle)
        ]

        let sessions = SessionSegmenter().segment(entries: entries)

        XCTAssertEqual(sessions.count, 2)
        XCTAssertEqual(sessions[0], TimelineSession(startTs: 0, endTs: 60_000, entries: [entries[0]]))
        XCTAssertEqual(sessions[1], TimelineSession(startTs: 361_000, endTs: 420_000, entries: [entries[1]]))
    }

    func testGapExactlyFiveMinutesStaysInSameSession() {
        let entries = [
            TimelineEntry(startTs: 0, endTs: 60_000, kind: .idle),
            TimelineEntry(startTs: 360_000, endTs: 420_000, kind: .idle)
        ]

        let sessions = SessionSegmenter().segment(entries: entries)

        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions[0], TimelineSession(startTs: 0, endTs: 420_000, entries: entries))
    }
}
