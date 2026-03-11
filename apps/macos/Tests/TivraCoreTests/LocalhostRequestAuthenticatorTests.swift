import Foundation
import XCTest
@testable import TivraCore

final class LocalhostRequestAuthenticatorTests: XCTestCase {
    func testAuthenticateAcceptsValidSignedRequest() throws {
        let body = try makeBody()
        let headers = makeSignedHeaders(
            body: body,
            timestamp: "1710000000",
            nonce: "nonce-1"
        )

        XCTAssertNoThrow(
            try LocalhostRequestAuthenticator.authenticate(
                method: "POST",
                path: "/events",
                headers: headers,
                body: body,
                secret: secret,
                nonceCache: InMemoryLocalhostNonceCache(),
                now: Date(timeIntervalSince1970: 1_710_000_000),
                configuration: .init(timestampTolerance: 60)
            )
        )
    }

    func testAuthenticateRejectsInvalidSignature() throws {
        let body = try makeBody()
        var headers = makeSignedHeaders(
            body: body,
            timestamp: "1710000000",
            nonce: "nonce-2"
        )
        headers[LocalhostRequestAuthenticator.signatureHeader] = "deadbeef"

        XCTAssertThrowsError(
            try LocalhostRequestAuthenticator.authenticate(
                method: "POST",
                path: "/events",
                headers: headers,
                body: body,
                secret: secret,
                nonceCache: InMemoryLocalhostNonceCache(),
                now: Date(timeIntervalSince1970: 1_710_000_000),
                configuration: .init(timestampTolerance: 60)
            )
        ) { error in
            XCTAssertEqual(
                error as? LocalhostRequestAuthenticationError,
                .invalidSignature
            )
        }
    }

    func testAuthenticateRejectsUnsignedRequest() throws {
        let body = try makeBody()

        XCTAssertThrowsError(
            try LocalhostRequestAuthenticator.authenticate(
                method: "POST",
                path: "/events",
                headers: [:],
                body: body,
                secret: secret,
                nonceCache: InMemoryLocalhostNonceCache(),
                now: Date(timeIntervalSince1970: 1_710_000_000),
                configuration: .init(timestampTolerance: 60)
            )
        ) { error in
            XCTAssertEqual(
                error as? LocalhostRequestAuthenticationError,
                .missingHeader(LocalhostRequestAuthenticator.timestampHeader)
            )
        }
    }

    func testAuthenticateRejectsTimestampOutsideTolerance() throws {
        let body = try makeBody()
        let headers = makeSignedHeaders(
            body: body,
            timestamp: "1710000000",
            nonce: "nonce-3"
        )

        XCTAssertThrowsError(
            try LocalhostRequestAuthenticator.authenticate(
                method: "POST",
                path: "/events",
                headers: headers,
                body: body,
                secret: secret,
                nonceCache: InMemoryLocalhostNonceCache(),
                now: Date(timeIntervalSince1970: 1_710_000_070),
                configuration: .init(timestampTolerance: 60)
            )
        ) { error in
            XCTAssertEqual(
                error as? LocalhostRequestAuthenticationError,
                .timestampOutOfRange
            )
        }
    }

    func testAuthenticateRejectsNonceReplay() throws {
        let body = try makeBody()
        let headers = makeSignedHeaders(
            body: body,
            timestamp: "1710000000",
            nonce: "nonce-4"
        )
        let nonceCache = InMemoryLocalhostNonceCache()
        let now = Date(timeIntervalSince1970: 1_710_000_000)

        try LocalhostRequestAuthenticator.authenticate(
            method: "POST",
            path: "/events",
            headers: headers,
            body: body,
            secret: secret,
            nonceCache: nonceCache,
            now: now,
            configuration: .init(timestampTolerance: 60)
        )

        XCTAssertThrowsError(
            try LocalhostRequestAuthenticator.authenticate(
                method: "POST",
                path: "/events",
                headers: headers,
                body: body,
                secret: secret,
                nonceCache: nonceCache,
                now: now,
                configuration: .init(timestampTolerance: 60)
            )
        ) { error in
            XCTAssertEqual(
                error as? LocalhostRequestAuthenticationError,
                .nonceReplay
            )
        }
    }

    private func makeSignedHeaders(body: Data, timestamp: String, nonce: String) -> [String: String] {
        let signature = LocalhostRequestAuthenticator.sign(
            method: "POST",
            path: "/events",
            timestamp: timestamp,
            nonce: nonce,
            body: body,
            secret: secret
        )

        return [
            LocalhostRequestAuthenticator.timestampHeader: timestamp,
            LocalhostRequestAuthenticator.nonceHeader: nonce,
            LocalhostRequestAuthenticator.signatureHeader: signature,
        ]
    }

    private func makeBody() throws -> Data {
        try JSONSerialization.data(
            withJSONObject: [
                "type": "heartbeat",
                "ts": 1_710_000_000_123,
                "source": "chromium",
                "payload": [
                    "domain": "openai.com",
                    "tabId": "tab-123",
                    "durationMs": 10000,
                ],
            ],
            options: [.sortedKeys]
        )
    }

    private let secret = "test-secret"
}
