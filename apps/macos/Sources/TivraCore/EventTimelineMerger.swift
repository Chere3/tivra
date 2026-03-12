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
            TivraDebugLogger.log(
                .mergeDecision,
                level: .debug,
                payload: [
                    "event_count": events.count,
                    "result_count": 0,
                    "status": "empty_input"
                ]
            )
            return []
        }

        let effectiveHorizon = max(horizonTs ?? lastTimestamp, lastTimestamp)
        TivraDebugLogger.log(
            .mergeDecision,
            level: .debug,
            payload: [
                "event_count": sortedEvents.count,
                "horizon_ts": effectiveHorizon,
                "last_event_ts": lastTimestamp
            ]
        )
        let idleEntries = extractIdleEntries(from: sortedEvents, horizonTs: effectiveHorizon)
        let browserEntries = extractBrowserEntries(from: sortedEvents, horizonTs: effectiveHorizon)
        let appEntries = extractAppEntries(from: sortedEvents, horizonTs: effectiveHorizon)

        let appEntriesWithoutIdle = subtract(entries: appEntries, removing: idleEntries)
        let browserEntriesWithoutIdle = subtract(entries: browserEntries, removing: idleEntries)
        let deduplicatedApps = subtractBrowserConflicts(from: appEntriesWithoutIdle, browserEntries: browserEntriesWithoutIdle)

        let result = (deduplicatedApps + browserEntriesWithoutIdle + idleEntries)
            .sorted { lhs, rhs in
                if lhs.startTs == rhs.startTs {
                    return lhs.endTs < rhs.endTs
                }
                return lhs.startTs < rhs.startTs
            }

        TivraDebugLogger.log(
            .mergeDecision,
            level: .info,
            payload: [
                "app_entries": appEntries.count,
                "browser_entries": browserEntries.count,
                "idle_entries": idleEntries.count,
                "result_entries": result.count
            ]
        )

        return result
    }

    private func extractAppEntries(from events: [TivraEvent], horizonTs: Int64) -> [TimelineEntry] {
        let appEvents = events.filter { $0.type == .appActive }
        var entries: [TimelineEntry] = []

        for (index, event) in appEvents.enumerated() {
            guard let payload = try? event.decodePayload(AppActivityPayload.self) else {
                TivraDebugLogger.log(
                    .mergeDecision,
                    level: .error,
                    payload: [
                        "event_type": event.type.rawValue,
                        "reason": "app_payload_decode_failed",
                        "ts": event.ts
                    ]
                )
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
                TivraDebugLogger.log(
                    .browserActivity,
                    level: .debug,
                    payload: [
                        "action": "close_interval",
                        "domain": active.payload.domain,
                        "end_ts": resolvedEndTs,
                        "source": active.source.rawValue,
                        "start_ts": active.startTs,
                        "tab_id": active.payload.tabId
                    ]
                )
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
                    TivraDebugLogger.log(
                        .browserActivity,
                        level: .error,
                        payload: [
                            "event_type": event.type.rawValue,
                            "reason": "tab_payload_decode_failed",
                            "source": event.source.rawValue,
                            "ts": event.ts
                        ]
                    )
                    continue
                }
                TivraDebugLogger.log(
                    .browserActivity,
                    level: .info,
                    payload: [
                        "action": "tab_active",
                        "domain": payload.domain,
                        "source": event.source.rawValue,
                        "tab_id": payload.tabId,
                        "ts": event.ts,
                        "window_id": payload.windowId
                    ]
                )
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
                TivraDebugLogger.log(
                    .browserActivity,
                    level: .debug,
                    payload: [
                        "action": "heartbeat",
                        "domain": payload.domain,
                        "duration_ms": payload.durationMs,
                        "source": event.source.rawValue,
                        "tab_id": payload.tabId,
                        "ts": event.ts
                    ]
                )
                current = active
            case .tabBlur, .windowBlur, .idleStart:
                TivraDebugLogger.log(
                    .browserActivity,
                    level: .debug,
                    payload: [
                        "action": "close_trigger",
                        "reason": event.type.rawValue,
                        "ts": event.ts
                    ]
                )
                closeCurrent(at: event.ts)
            case .appActive:
                guard
                    let active = current,
                    let payload = try? event.decodePayload(AppActivityPayload.self)
                else {
                    continue
                }

                let switchedToDifferentBrowser =
                    payload.bundleIdentifier.isRecognizedBrowserBundleID
                    && !payload.bundleIdentifier.belongsToBrowserSource(active.source)
                let switchedToNonBrowser = !payload.bundleIdentifier.isRecognizedBrowserBundleID

                guard switchedToDifferentBrowser || switchedToNonBrowser else {
                    continue
                }

                TivraDebugLogger.log(
                    .browserActivity,
                    level: .debug,
                    payload: [
                        "action": "close_trigger",
                        "bundle_id": payload.bundleIdentifier,
                        "reason": event.type.rawValue,
                        "source": active.source.rawValue,
                        "ts": event.ts
                    ]
                )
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

        let resolved = appEntries.flatMap { entry in
            guard case let .app(payload) = entry.kind, payload.bundleIdentifier.isRecognizedBrowserBundleID else {
                return [entry]
            }

            return subtract(entry: entry, removing: browserIntervals)
        }

        TivraDebugLogger.log(
            .mergeDecision,
            level: .debug,
            payload: [
                "browser_conflicts": browserIntervals.count,
                "input_app_entries": appEntries.count,
                "resolved_app_entries": resolved.count
            ]
        )

        return resolved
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

    func belongsToBrowserSource(_ source: TivraEventSource) -> Bool {
        switch source {
        case .chromium:
            return Self.chromiumBundleIdentifiers.contains(self)
        case .firefox:
            return Self.firefoxBundleIdentifiers.contains(self)
        case .safari:
            return self == "com.apple.Safari"
        default:
            return false
        }
    }

    static let chromiumBundleIdentifiers: Set<String> = [
        "com.google.Chrome",
        "com.google.Chrome.canary",
        "com.brave.Browser",
        "com.brave.Browser.beta",
        "company.thebrowser.Browser",
        "com.microsoft.edgemac",
        "com.operasoftware.Opera",
        "com.operasoftware.OperaNext"
    ]

    static let firefoxBundleIdentifiers: Set<String> = [
        "org.mozilla.firefox",
        "org.mozilla.firefoxdeveloperedition"
    ]

    static let browserBundleIdentifiers: Set<String> =
        Set(["com.apple.Safari"])
        .union(chromiumBundleIdentifiers)
        .union(firefoxBundleIdentifiers)
}
