import Foundation
import GRDB

public final class DatabaseManager {

    // MARK: - Singleton

    public static let shared = DatabaseManager()

    // MARK: - Private state

    private let dbPool: DatabasePool

    // MARK: - Init

    private init() {
        let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let tivraDir = appSupport.appendingPathComponent("Tivra", isDirectory: true)

        try! FileManager.default.createDirectory(
            at: tivraDir,
            withIntermediateDirectories: true
        )

        let dbURL = tivraDir.appendingPathComponent("tivra.db")
        let encryptionConfiguration = DatabaseEncryptionSettings.current()
        let databaseKey = try? encryptionConfiguration.keyProvider?()
        Self.logEncryptionConfiguration(
            encryptionConfiguration,
            hasKey: databaseKey != nil
        )
        // TODO: Pass `databaseKey` into GRDB configuration once SQLCipher is linked.
        // Current builds intentionally keep the DB unencrypted while we validate key provisioning end-to-end.
        dbPool = try! DatabasePool(path: dbURL.path)

        try! migrate()
    }

    // MARK: - Migration

    private func migrate() throws {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1_create_tivra_events") { db in
            try db.create(table: TivraEvent.databaseTableName, ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("type",    .text).notNull()
                t.column("ts",      .integer).notNull()
                t.column("source",  .text).notNull()
                t.column("payload", .blob).notNull()
            }

            try db.create(
                index: "idx_tivra_events_ts",
                on: TivraEvent.databaseTableName,
                columns: ["ts"],
                ifNotExists: true
            )
        }

        try migrator.migrate(dbPool)
    }

    // MARK: - Public API

    /// Insert a single event, mutating its `id` upon success.
    public func insert(_ event: inout TivraEvent) throws {
        try dbPool.write { db in
            try event.insert(db)
        }
        TivraDebugLogger.log(
            .storage,
            level: .debug,
            payload: [
                "event_id": event.id.map { Int64($0) } ?? NSNull(),
                "event_type": event.type.rawValue,
                "source": event.source.rawValue,
                "ts": event.ts
            ]
        )
    }

    /// Fetch the most recent `limit` events, newest first.
    public func fetchRecent(limit: Int = 100) throws -> [TivraEvent] {
        let events = try dbPool.read { db in
            try TivraEvent
                .order(TivraEvent.Columns.ts.desc)
                .limit(limit)
                .fetchAll(db)
        }
        TivraDebugLogger.log(
            .storage,
            level: .debug,
            payload: [
                "fetch": "recent",
                "limit": limit,
                "result_count": events.count
            ]
        )
        return events
    }

    /// Fetch events in ascending timestamp order, optionally constrained to a time range.
    public func fetchEvents(fromTs: Int64? = nil, toTs: Int64? = nil) throws -> [TivraEvent] {
        let events = try dbPool.read { db in
            var request = TivraEvent.order(TivraEvent.Columns.ts.asc)

            if let fromTs {
                request = request.filter(TivraEvent.Columns.ts >= fromTs)
            }

            if let toTs {
                request = request.filter(TivraEvent.Columns.ts <= toTs)
            }

            return try request.fetchAll(db)
        }
        TivraDebugLogger.log(
            .storage,
            level: .debug,
            payload: [
                "fetch": "events",
                "from_ts": fromTs.map { Int64($0) } ?? NSNull(),
                "result_count": events.count,
                "to_ts": toTs.map { Int64($0) } ?? NSNull()
            ]
        )
        return events
    }

    public func fetchTimeline(fromTs: Int64? = nil, toTs: Int64? = nil) throws -> [TimelineEntry] {
        let events = try fetchEvents(fromTs: fromTs, toTs: toTs)
        let timeline = EventTimelineMerger().merge(events: events, horizonTs: toTs)
        TivraDebugLogger.log(
            .storage,
            level: .info,
            payload: [
                "fetch": "timeline",
                "from_ts": fromTs.map { Int64($0) } ?? NSNull(),
                "input_events": events.count,
                "result_count": timeline.count,
                "to_ts": toTs.map { Int64($0) } ?? NSNull()
            ]
        )
        return timeline
    }

    public func fetchSessions(fromTs: Int64? = nil, toTs: Int64? = nil) throws -> [TimelineSession] {
        let timeline = try fetchTimeline(fromTs: fromTs, toTs: toTs)
        let sessions = SessionSegmenter().segment(entries: timeline)
        TivraDebugLogger.log(
            .storage,
            level: .info,
            payload: [
                "fetch": "sessions",
                "from_ts": fromTs.map { Int64($0) } ?? NSNull(),
                "input_entries": timeline.count,
                "result_count": sessions.count,
                "to_ts": toTs.map { Int64($0) } ?? NSNull()
            ]
        )
        return sessions
    }

    private static func logEncryptionConfiguration(
        _ configuration: DatabaseEncryptionConfiguration,
        hasKey: Bool
    ) {
        let action: String
        let level: TivraDebugLogLevel

        switch configuration.mode {
        case .disabled:
            action = "encryption_disabled"
            level = .debug
        case .prepared:
            action = "encryption_prepared"
            level = .info
        case .sqlCipher:
            action = "sqlcipher_requested_but_not_enabled"
            level = .error
        }

        TivraDebugLogger.log(
            .storage,
            level: level,
            payload: [
                "action": action,
                "has_key": hasKey
            ]
        )
    }
}
