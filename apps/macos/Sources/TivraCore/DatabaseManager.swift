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
    }

    /// Fetch the most recent `limit` events, newest first.
    public func fetchRecent(limit: Int = 100) throws -> [TivraEvent] {
        try dbPool.read { db in
            try TivraEvent
                .order(TivraEvent.Columns.ts.desc)
                .limit(limit)
                .fetchAll(db)
        }
    }

    /// Fetch events in ascending timestamp order, optionally constrained to a time range.
    public func fetchEvents(fromTs: Int64? = nil, toTs: Int64? = nil) throws -> [TivraEvent] {
        try dbPool.read { db in
            var request = TivraEvent.order(TivraEvent.Columns.ts.asc)

            if let fromTs {
                request = request.filter(TivraEvent.Columns.ts >= fromTs)
            }

            if let toTs {
                request = request.filter(TivraEvent.Columns.ts <= toTs)
            }

            return try request.fetchAll(db)
        }
    }

    public func fetchTimeline(fromTs: Int64? = nil, toTs: Int64? = nil) throws -> [TimelineEntry] {
        let events = try fetchEvents(fromTs: fromTs, toTs: toTs)
        return EventTimelineMerger().merge(events: events, horizonTs: toTs)
    }

    public func fetchSessions(fromTs: Int64? = nil, toTs: Int64? = nil) throws -> [TimelineSession] {
        let timeline = try fetchTimeline(fromTs: fromTs, toTs: toTs)
        return SessionSegmenter().segment(entries: timeline)
    }
}
