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
            return []
        }

        var sessions: [TimelineSession] = []
        var currentEntries = [firstEntry]
        var currentStart = firstEntry.startTs
        var currentEnd = firstEntry.endTs

        for entry in sortedEntries.dropFirst() {
            let gap = entry.startTs - currentEnd

            if gap > maxGapMs {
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

        return sessions
    }
}
