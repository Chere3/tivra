import CryptoKit
import Foundation

public enum LocalhostRequestAuthenticationError: Error, Equatable {
    case missingHeader(String)
    case invalidTimestamp
    case timestampOutOfRange
    case nonceReplay
    case invalidSignature
}

extension LocalhostRequestAuthenticationError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case let .missingHeader(name):
            return "Missing required auth header: \(name)"
        case .invalidTimestamp:
            return "Invalid auth timestamp"
        case .timestampOutOfRange:
            return "Auth timestamp outside allowed tolerance"
        case .nonceReplay:
            return "Auth nonce has already been used"
        case .invalidSignature:
            return "Invalid request signature"
        }
    }
}

public struct LocalhostRequestAuthenticationConfiguration {
    public let timestampTolerance: TimeInterval

    public init(timestampTolerance: TimeInterval = 60) {
        self.timestampTolerance = timestampTolerance
    }
}

public protocol LocalhostNonceCache {
    @discardableResult
    func insertIfUnique(_ nonce: String, now: Date) -> Bool
}

public final class InMemoryLocalhostNonceCache: LocalhostNonceCache {
    private let queue = DispatchQueue(label: "com.chere3.focusflow.localhost-nonce-cache")
    private let ttl: TimeInterval
    private var entries: [String: Date] = [:]

    public init(ttl: TimeInterval = 120) {
        self.ttl = ttl
    }

    @discardableResult
    public func insertIfUnique(_ nonce: String, now: Date) -> Bool {
        queue.sync {
            let cutoff = now.addingTimeInterval(-ttl)
            entries = entries.filter { $0.value >= cutoff }

            guard entries[nonce] == nil else {
                return false
            }

            entries[nonce] = now
            return true
        }
    }
}

public enum LocalhostRequestAuthenticator {
    public static let timestampHeader = "x-tivra-timestamp"
    public static let nonceHeader = "x-tivra-nonce"
    public static let signatureHeader = "x-tivra-signature"

    public static func sign(
        method: String,
        path: String,
        timestamp: String,
        nonce: String,
        body: Data,
        secret: String
    ) -> String {
        let payload = signingPayload(
            method: method,
            path: path,
            timestamp: timestamp,
            nonce: nonce,
            body: body
        )
        let key = SymmetricKey(data: Data(secret.utf8))
        let code = HMAC<SHA256>.authenticationCode(for: payload, using: key)
        return Data(code).map { String(format: "%02x", $0) }.joined()
    }

    public static func authenticate(
        method: String,
        path: String,
        headers: [String: String],
        body: Data,
        secret: String,
        nonceCache: LocalhostNonceCache,
        now: Date = Date(),
        configuration: LocalhostRequestAuthenticationConfiguration = .init()
    ) throws {
        let normalizedHeaders = Dictionary(
            uniqueKeysWithValues: headers.map { ($0.key.lowercased(), $0.value) }
        )

        guard let timestamp = normalizedHeaders[timestampHeader], !timestamp.isEmpty else {
            throw LocalhostRequestAuthenticationError.missingHeader(timestampHeader)
        }

        guard let nonce = normalizedHeaders[nonceHeader], !nonce.isEmpty else {
            throw LocalhostRequestAuthenticationError.missingHeader(nonceHeader)
        }

        guard let signature = normalizedHeaders[signatureHeader], !signature.isEmpty else {
            throw LocalhostRequestAuthenticationError.missingHeader(signatureHeader)
        }

        guard let timestampValue = TimeInterval(timestamp) else {
            throw LocalhostRequestAuthenticationError.invalidTimestamp
        }

        let skew = abs(now.timeIntervalSince1970 - timestampValue)
        guard skew <= configuration.timestampTolerance else {
            throw LocalhostRequestAuthenticationError.timestampOutOfRange
        }

        let expectedSignature = sign(
            method: method,
            path: path,
            timestamp: timestamp,
            nonce: nonce,
            body: body,
            secret: secret
        )

        guard constantTimeEquals(expectedSignature, signature.lowercased()) else {
            throw LocalhostRequestAuthenticationError.invalidSignature
        }

        guard nonceCache.insertIfUnique(nonce, now: now) else {
            throw LocalhostRequestAuthenticationError.nonceReplay
        }
    }

    private static func signingPayload(
        method: String,
        path: String,
        timestamp: String,
        nonce: String,
        body: Data
    ) -> Data {
        var payload = Data()
        payload.append(Data(method.uppercased().utf8))
        payload.append(Data("\n".utf8))
        payload.append(Data(path.utf8))
        payload.append(Data("\n".utf8))
        payload.append(Data(timestamp.utf8))
        payload.append(Data("\n".utf8))
        payload.append(Data(nonce.utf8))
        payload.append(Data("\n".utf8))
        payload.append(body)
        return payload
    }

    private static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let lhsData = Array(lhs.utf8)
        let rhsData = Array(rhs.utf8)

        guard lhsData.count == rhsData.count else {
            return false
        }

        var diff: UInt8 = 0
        for index in lhsData.indices {
            diff |= lhsData[index] ^ rhsData[index]
        }

        return diff == 0
    }
}
