import Foundation
import GRDB

// MARK: - Event types

public enum TivraEventType: String, Codable {
    case appActive   = "app_active"
    case tabActive   = "tab_active"
    case tabBlur     = "tab_blur"
    case windowBlur  = "window_blur"
    case idleStart   = "idle_start"
    case idleEnd     = "idle_end"
    case heartbeat   = "heartbeat"
}

public enum TivraEventSource: String, Codable {
    case chromium
    case firefox
    case safari
    case macos
}

// MARK: - Payload types

public struct AppActivityPayload: Codable, Equatable {
    public let bundleIdentifier: String
    public let localizedName: String
    public let processIdentifier: Int32

    public init(bundleIdentifier: String, localizedName: String, processIdentifier: Int32) {
        self.bundleIdentifier = bundleIdentifier
        self.localizedName = localizedName
        self.processIdentifier = processIdentifier
    }
}

public struct TabPayload: Codable, Equatable {
    public let domain: String
    public let title: String
    public let tabId: String
    public let windowId: String
    public let url: String

    public init(domain: String, title: String, tabId: String, windowId: String, url: String) {
        self.domain = domain
        self.title = title
        self.tabId = tabId
        self.windowId = windowId
        self.url = url
    }
}

public struct IdlePayload: Codable, Equatable {
    public let idleTimeSeconds: Int

    public init(idleTimeSeconds: Int) {
        self.idleTimeSeconds = idleTimeSeconds
    }
}

public struct HeartbeatPayload: Codable, Equatable {
    public let domain: String
    public let tabId: String
    public let durationMs: Int

    public init(domain: String, tabId: String, durationMs: Int) {
        self.domain = domain
        self.tabId = tabId
        self.durationMs = durationMs
    }
}

// MARK: - TivraEvent

public struct TivraEvent: Identifiable {
    public var id: Int64?
    public var type: TivraEventType
    public var ts: Int64          // unix ms
    public var source: TivraEventSource
    public var payload: Data      // JSON blob

    public init(
        id: Int64? = nil,
        type: TivraEventType,
        ts: Int64,
        source: TivraEventSource,
        payload: Data
    ) {
        self.id = id
        self.type = type
        self.ts = ts
        self.source = source
        self.payload = payload
    }

    /// Convenience init from a Codable payload value.
    public init<P: Encodable>(
        type: TivraEventType,
        ts: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        source: TivraEventSource,
        payload: P
    ) throws {
        self.id = nil
        self.type = type
        self.ts = ts
        self.source = source
        self.payload = try JSONEncoder().encode(payload)
    }

    public func decodePayload<P: Decodable>(_ type: P.Type) throws -> P {
        try JSONDecoder().decode(P.self, from: payload)
    }
}

// MARK: - GRDB conformances

extension TivraEvent: FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "tivra_events"

    enum Columns {
        static let id      = Column(CodingKeys.id)
        static let type    = Column(CodingKeys.type)
        static let ts      = Column(CodingKeys.ts)
        static let source  = Column(CodingKeys.source)
        static let payload = Column(CodingKeys.payload)
    }

    enum CodingKeys: String, CodingKey {
        case id, type, ts, source, payload
    }

    public init(row: Row) throws {
        id      = row[Columns.id]
        type    = TivraEventType(rawValue: row[Columns.type]) ?? .heartbeat
        ts      = row[Columns.ts]
        source  = TivraEventSource(rawValue: row[Columns.source]) ?? .macos
        payload = row[Columns.payload]
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container[Columns.id]      = id
        container[Columns.type]    = type.rawValue
        container[Columns.ts]      = ts
        container[Columns.source]  = source.rawValue
        container[Columns.payload] = payload
    }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
