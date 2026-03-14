import Foundation
import XCTest
@testable import TivraCore

final class TivraDebugLoggerTests: XCTestCase {
    private final class CapturedLines: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var values: [String] = []

        func append(_ line: String) {
            lock.lock()
            defer { lock.unlock() }
            values.append(line)
        }
    }

    override func tearDown() {
        TivraDebugLogger.resetForTesting()
        super.tearDown()
    }

    func testFormatLineIncludesISOTimestampCategoryLevelAndCompactPayloadJSON() {
        let date = Date(timeIntervalSince1970: 1_710_000_000.123)

        let line = TivraDebugLogger.formatLine(
            category: .frontmostApp,
            level: .info,
            date: date,
            payload: [
                "bundle_id": "com.apple.Safari",
                "pid": 123,
                "trigger": "activation"
            ]
        )

        XCTAssertEqual(
            line,
            #"2024-03-09T16:00:00.123Z FRONTMOST_APP INFO {"bundle_id":"com.apple.Safari","pid":123,"trigger":"activation"}"#
        )
    }

    func testDisabledLoggerDoesNotEmitOrEvaluatePayload() {
        let capturedLines = CapturedLines()
        var payloadEvaluations = 0

        TivraDebugLogger.configureForTesting(enabled: false) { line in
            capturedLines.append(line)
        }

        TivraDebugLogger.log(.storage, level: .debug, payload: makePayload(counter: &payloadEvaluations))

        XCTAssertEqual(payloadEvaluations, 0)
        XCTAssertTrue(capturedLines.values.isEmpty)
    }

    func testEnvironmentParserAcceptsEnabledAndDisabledValues() {
        XCTAssertTrue(TivraDebugLogger.isEnabled(in: ["TIVRA_DEBUG_LOGS": "1"]))
        XCTAssertTrue(TivraDebugLogger.isEnabled(in: ["TIVRA_DEBUG_LOGS": "true"]))
        XCTAssertFalse(TivraDebugLogger.isEnabled(in: [:]))
        XCTAssertFalse(TivraDebugLogger.isEnabled(in: ["TIVRA_DEBUG_LOGS": "0"]))
    }

    private func makePayload(counter: inout Int) -> [String: TivraDebugLogValue] {
        counter += 1
        return ["result_count": 1]
    }
}
