import Foundation

public struct TimelineSession: Equatable {
    public let startTs: Int64
    public let endTs: Int64
    public let entries: [TimelineEntry]

    public init(startTs: Int64, endTs: Int64, entries: [TimelineEntry]) {
        self.startTs = startTs
        self.endTs = endTs
        self.entries = entries
    }
}

public struct SessionSegmenter {
    public let maxGapMs: Int64

    public init(maxGapMs: Int64 = 5 * 60 * 1_000) {
        self.maxGapMs = maxGapMs
    }

    public func segment(entries: [TimelineEntry]) -> [TimelineSession] {
        let sortedEntries = entries.sorted { lhs, rhs in
            if lhs.startTs == rhs.startTs {
                return lhs.endTs < rhs.endTs
            }
            return lhs.startTs < rhs.startTs
        }

        guard let firstEntry = sortedEntries.first else {
            TivraDebugLogger.log(
                .sessionSegment,
                level: .debug,
                payload: [
                    "entry_count": entries.count,
                    "result_sessions": 0
                ]
            )
            return []
        }

        var sessions: [TimelineSession] = []
        var currentEntries = [firstEntry]
        var currentStart = firstEntry.startTs
        var currentEnd = firstEntry.endTs

        for entry in sortedEntries.dropFirst() {
            let gap = entry.startTs - currentEnd

            if gap > maxGapMs {
                TivraDebugLogger.log(
                    .sessionSegment,
                    level: .info,
                    payload: [
                        "action": "split_session",
                        "gap_ms": gap,
                        "max_gap_ms": maxGapMs,
                        "session_end_ts": currentEnd,
                        "next_entry_ts": entry.startTs
                    ]
                )
                sessions.append(
                    TimelineSession(
                        startTs: currentStart,
                        endTs: currentEnd,
                        entries: currentEntries
                    )
                )
                currentEntries = [entry]
                currentStart = entry.startTs
                currentEnd = entry.endTs
                continue
            }

            currentEntries.append(entry)
            currentEnd = max(currentEnd, entry.endTs)
        }

        sessions.append(
            TimelineSession(
                startTs: currentStart,
                endTs: currentEnd,
                entries: currentEntries
            )
        )

        TivraDebugLogger.log(
            .sessionSegment,
            level: .info,
            payload: [
                "entry_count": sortedEntries.count,
                "max_gap_ms": maxGapMs,
                "result_sessions": sessions.count
            ]
        )

        return sessions
    }
}
