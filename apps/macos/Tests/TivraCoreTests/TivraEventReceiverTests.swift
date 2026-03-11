import Foundation
import XCTest
@testable import TivraCore

final class TivraEventReceiverTests: XCTestCase {
    func testDecodeRequestAcceptsValidHeartbeatEvent() throws {
        let body = try XCTUnwrap(
            """
            {
              "type": "heartbeat",
              "ts": 1710000000123,
              "source": "chromium",
              "payload": {
                "domain": "openai.com",
                "tabId": "tab-123",
                "durationMs": 10000
              }
            }
            """.data(using: .utf8)
        )

        let event = try TivraEventReceiver.decodeRequest(method: "POST", path: "/events", body: body)

        XCTAssertEqual(event.type, .heartbeat)
        XCTAssertEqual(event.ts, 1_710_000_000_123)
        XCTAssertEqual(event.source, .chromium)
        XCTAssertEqual(
            try event.decodePayload(HeartbeatPayload.self),
            HeartbeatPayload(domain: "openai.com", tabId: "tab-123", durationMs: 10_000)
        )
    }

    func testDecodeRequestRejectsUnknownEventType() throws {
        let body = try makeBody([
            "type": "not_real",
            "ts": 1_710_000_000_123,
            "source": "chromium",
            "payload": [
                "domain": "openai.com",
                "tabId": "tab-123",
                "durationMs": 10000
            ]
        ])

        XCTAssertThrowsError(try TivraEventReceiver.decodeRequest(method: "POST", path: "/events", body: body)) { error in
            XCTAssertEqual(error as? TivraEventReceiverError, .unknownEventType("not_real"))
        }
    }

    func testDecodeRequestRejectsMissingTimestamp() throws {
        let body = try makeBody([
            "type": "heartbeat",
            "source": "chromium",
            "payload": [
                "domain": "openai.com",
                "tabId": "tab-123",
                "durationMs": 10000
            ]
        ])

        XCTAssertThrowsError(try TivraEventReceiver.decodeRequest(method: "POST", path: "/events", body: body)) { error in
            XCTAssertEqual(error as? TivraEventReceiverError, .missingField("ts"))
        }
    }

    func testDecodeRequestRejectsFractionalTimestamp() throws {
        let body = try makeBody([
            "type": "heartbeat",
            "ts": 1_710_000_000_123.5,
            "source": "chromium",
            "payload": [
                "domain": "openai.com",
                "tabId": "tab-123",
                "durationMs": 10000
            ]
        ])

        XCTAssertThrowsError(try TivraEventReceiver.decodeRequest(method: "POST", path: "/events", body: body)) { error in
            XCTAssertEqual(error as? TivraEventReceiverError, .invalidField("ts"))
        }
    }

    func testDecodeRequestRejectsUnknownSource() throws {
        let body = try makeBody([
            "type": "heartbeat",
            "ts": 1_710_000_000_123,
            "source": "browserx",
            "payload": [
                "domain": "openai.com",
                "tabId": "tab-123",
                "durationMs": 10000
            ]
        ])

        XCTAssertThrowsError(try TivraEventReceiver.decodeRequest(method: "POST", path: "/events", body: body)) { error in
            XCTAssertEqual(error as? TivraEventReceiverError, .unknownSource("browserx"))
        }
    }

    func testDecodeRequestRejectsPayloadThatDoesNotMatchType() throws {
        let body = try makeBody([
            "type": "idle_start",
            "ts": 1_710_000_000_123,
            "source": "chromium",
            "payload": [
                "domain": "openai.com"
            ]
        ])

        XCTAssertThrowsError(try TivraEventReceiver.decodeRequest(method: "POST", path: "/events", body: body)) { error in
            XCTAssertEqual(error as? TivraEventReceiverError, .invalidPayload(.idleStart))
        }
    }

    func testDecodeRequestRejectsWrongMethodAndPath() throws {
        let body = try makeBody([
            "type": "heartbeat",
            "ts": 1_710_000_000_123,
            "source": "chromium",
            "payload": [
                "domain": "openai.com",
                "tabId": "tab-123",
                "durationMs": 10000
            ]
        ])

        XCTAssertThrowsError(try TivraEventReceiver.decodeRequest(method: "GET", path: "/events", body: body)) { error in
            XCTAssertEqual(error as? TivraEventReceiverError, .invalidMethod("GET"))
        }

        XCTAssertThrowsError(try TivraEventReceiver.decodeRequest(method: "POST", path: "/wrong", body: body)) { error in
            XCTAssertEqual(error as? TivraEventReceiverError, .invalidPath("/wrong"))
        }
    }

    private func makeBody(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }
}
