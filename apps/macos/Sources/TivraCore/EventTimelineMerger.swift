import Foundation

public enum TimelineEntryKind: Equatable {
    case app(AppActivityPayload)
    case browser(TabPayload, TivraEventSource)
    case idle
}

public struct TimelineEntry: Equatable {
    public let startTs: Int64
    public let endTs: Int64
    public let kind: TimelineEntryKind

    public init(startTs: Int64, endTs: Int64, kind: TimelineEntryKind) {
        self.startTs = startTs
        self.endTs = endTs
        self.kind = kind
    }
}

public struct EventTimelineMerger {
    public init() {}

    public func merge(events: [TivraEvent], horizonTs: Int64? = nil) -> [TimelineEntry] {
        let sortedEvents = events.sorted { lhs, rhs in
            if lhs.ts == rhs.ts {
                return lhs.type.rawValue < rhs.type.rawValue
            }
            return lhs.ts < rhs.ts
        }

        guard let lastTimestamp = sortedEvents.last?.ts ?? horizonTs else {
            return []
        }

        let effectiveHorizon = max(horizonTs ?? lastTimestamp, lastTimestamp)
        let idleEntries = extractIdleEntries(from: sortedEvents, horizonTs: effectiveHorizon)
        let browserEntries = extractBrowserEntries(from: sortedEvents, horizonTs: effectiveHorizon)
        let appEntries = extractAppEntries(from: sortedEvents, horizonTs: effectiveHorizon)

        let appEntriesWithoutIdle = subtract(entries: appEntries, removing: idleEntries)
        let browserEntriesWithoutIdle = subtract(entries: browserEntries, removing: idleEntries)
        let deduplicatedApps = subtractBrowserConflicts(from: appEntriesWithoutIdle, browserEntries: browserEntriesWithoutIdle)

        return (deduplicatedApps + browserEntriesWithoutIdle + idleEntries)
            .sorted { lhs, rhs in
                if lhs.startTs == rhs.startTs {
                    return lhs.endTs < rhs.endTs
                }
                return lhs.startTs < rhs.startTs
            }
    }

    private func extractAppEntries(from events: [TivraEvent], horizonTs: Int64) -> [TimelineEntry] {
        let appEvents = events.filter { $0.type == .appActive }
        var entries: [TimelineEntry] = []

        for (index, event) in appEvents.enumerated() {
            guard let payload = try? event.decodePayload(AppActivityPayload.self) else {
                continue
            }

            let endTs = index + 1 < appEvents.count ? appEvents[index + 1].ts : horizonTs
            guard endTs > event.ts else {
                continue
            }

            entries.append(
                TimelineEntry(
                    startTs: event.ts,
                    endTs: endTs,
                    kind: .app(payload)
                )
            )
        }

        return entries
    }

    private func extractIdleEntries(from events: [TivraEvent], horizonTs: Int64) -> [TimelineEntry] {
        var entries: [TimelineEntry] = []
        var idleStartTs: Int64?

        for event in events {
            switch event.type {
            case .idleStart:
                idleStartTs = idleStartTs ?? event.ts
            case .idleEnd:
                guard let startTs = idleStartTs, event.ts > startTs else {
                    idleStartTs = nil
                    continue
                }

                entries.append(TimelineEntry(startTs: startTs, endTs: event.ts, kind: .idle))
                idleStartTs = nil
            default:
                break
            }
        }

        if let startTs = idleStartTs, horizonTs > startTs {
            entries.append(TimelineEntry(startTs: startTs, endTs: horizonTs, kind: .idle))
        }

        return entries
    }

    private func extractBrowserEntries(from events: [TivraEvent], horizonTs: Int64) -> [TimelineEntry] {
        struct ActiveBrowserState {
            var startTs: Int64
            var lastSeenTs: Int64
            var payload: TabPayload
            var source: TivraEventSource
        }

        var entries: [TimelineEntry] = []
        var current: ActiveBrowserState?

        func closeCurrent(at endTs: Int64) {
            guard let active = current else { return }
            let resolvedEndTs = max(min(endTs, horizonTs), active.startTs)
            if resolvedEndTs > active.startTs {
                entries.append(
                    TimelineEntry(
                        startTs: active.startTs,
                        endTs: resolvedEndTs,
                        kind: .browser(active.payload, active.source)
                    )
                )
            }
            current = nil
        }

        for event in events {
            switch event.type {
            case .tabActive:
                closeCurrent(at: event.ts)
                guard let payload = try? event.decodePayload(TabPayload.self) else {
                    continue
                }
                current = ActiveBrowserState(
                    startTs: event.ts,
                    lastSeenTs: event.ts,
                    payload: payload,
                    source: event.source
                )
            case .heartbeat:
                guard
                    var active = current,
                    let payload = try? event.decodePayload(HeartbeatPayload.self),
                    payload.tabId == active.payload.tabId,
                    event.source == active.source
                else {
                    continue
                }

                active.lastSeenTs = max(active.lastSeenTs, event.ts)
                current = active
            case .tabBlur, .windowBlur, .idleStart:
                closeCurrent(at: event.ts)
            case .appActive:
                guard
                    let active = current,
                    let payload = try? event.decodePayload(AppActivityPayload.self),
                    !payload.bundleIdentifier.isRecognizedBrowserBundleID
                else {
                    continue
                }

                _ = active
                closeCurrent(at: event.ts)
            default:
                break
            }
        }

        if let active = current {
            closeCurrent(at: max(active.lastSeenTs, horizonTs))
        }

        return entries
    }

    private func subtractBrowserConflicts(from appEntries: [TimelineEntry], browserEntries: [TimelineEntry]) -> [TimelineEntry] {
        let browserIntervals = browserEntries.filter { entry in
            if case .browser = entry.kind {
                return true
            }
            return false
        }

        return appEntries.flatMap { entry in
            guard case let .app(payload) = entry.kind, payload.bundleIdentifier.isRecognizedBrowserBundleID else {
                return [entry]
            }

            return subtract(entry: entry, removing: browserIntervals)
        }
    }

    private func subtract(entries: [TimelineEntry], removing masks: [TimelineEntry]) -> [TimelineEntry] {
        entries.flatMap { subtract(entry: $0, removing: masks) }
    }

    private func subtract(entry: TimelineEntry, removing masks: [TimelineEntry]) -> [TimelineEntry] {
        var fragments = [entry]

        for mask in masks {
            fragments = fragments.flatMap { fragment in
                guard overlaps(fragment, mask) else {
                    return [fragment]
                }

                var result: [TimelineEntry] = []

                if mask.startTs > fragment.startTs {
                    result.append(
                        TimelineEntry(
                            startTs: fragment.startTs,
                            endTs: min(mask.startTs, fragment.endTs),
                            kind: fragment.kind
                        )
                    )
                }

                if mask.endTs < fragment.endTs {
                    result.append(
                        TimelineEntry(
                            startTs: max(mask.endTs, fragment.startTs),
                            endTs: fragment.endTs,
                            kind: fragment.kind
                        )
                    )
                }

                return result.filter { $0.endTs > $0.startTs }
            }
        }

        return fragments
    }

    private func overlaps(_ lhs: TimelineEntry, _ rhs: TimelineEntry) -> Bool {
        lhs.startTs < rhs.endTs && rhs.startTs < lhs.endTs
    }
}

private extension String {
    var isRecognizedBrowserBundleID: Bool {
        Self.browserBundleIdentifiers.contains(self)
    }

    static let browserBundleIdentifiers: Set<String> = [
        "com.apple.Safari",
        "com.google.Chrome",
        "com.google.Chrome.canary",
        "com.brave.Browser",
        "com.brave.Browser.beta",
        "company.thebrowser.Browser",
        "com.microsoft.edgemac",
        "org.mozilla.firefox",
        "org.mozilla.firefoxdeveloperedition",
        "com.operasoftware.Opera",
        "com.operasoftware.OperaNext"
    ]
}
