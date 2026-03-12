import Foundation
import IOKit
import TivraCore

@MainActor
final class IdleMonitor {
    private let idleThresholdSeconds: Int
    private let pollInterval: TimeInterval
    private let onEvent: (TivraEvent) -> Void
    private var pollTimer: Timer?
    private var isIdle = false

    init(
        idleThresholdSeconds: Int = 60,
        pollInterval: TimeInterval = 5,
        onEvent: @escaping (TivraEvent) -> Void
    ) {
        self.idleThresholdSeconds = idleThresholdSeconds
        self.pollInterval = pollInterval
        self.onEvent = onEvent
    }

    func start() {
        guard pollTimer == nil else { return }

        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sampleIdleState()
            }
        }

        sampleIdleState()
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func sampleIdleState() {
        guard let idleTimeSeconds = systemIdleTimeSeconds() else {
            return
        }

        if !isIdle, idleTimeSeconds >= idleThresholdSeconds {
            isIdle = true
            TivraDebugLogger.log(
                .idleState,
                level: .info,
                payload: [
                    "idle_seconds": idleTimeSeconds,
                    "threshold_seconds": idleThresholdSeconds,
                    "transition": "entered_idle"
                ]
            )
            emitIdleEvent(type: .idleStart, idleTimeSeconds: idleTimeSeconds)
        } else if isIdle, idleTimeSeconds < idleThresholdSeconds {
            isIdle = false
            TivraDebugLogger.log(
                .idleState,
                level: .info,
                payload: [
                    "idle_seconds": idleTimeSeconds,
                    "threshold_seconds": idleThresholdSeconds,
                    "transition": "resumed_activity"
                ]
            )
            emitIdleEvent(type: .idleEnd, idleTimeSeconds: idleTimeSeconds)
        }
    }

    private func emitIdleEvent(type: TivraEventType, idleTimeSeconds: Int) {
        do {
            let event = try TivraEvent(
                type: type,
                source: .macos,
                payload: IdlePayload(idleTimeSeconds: idleTimeSeconds)
            )
            TivraDebugLogger.log(
                .idleState,
                level: .debug,
                payload: [
                    "event_type": type.rawValue,
                    "idle_seconds": idleTimeSeconds,
                    "ts": event.ts
                ]
            )
            onEvent(event)
        } catch {
            TivraDebugLogger.log(
                .idleState,
                level: .error,
                payload: [
                    "error": error.localizedDescription,
                    "event_type": type.rawValue
                ]
            )
        }
    }

    private func systemIdleTimeSeconds() -> Int? {
        let matching = IOServiceMatching("IOHIDSystem")
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)

        guard service != 0 else {
            return nil
        }

        defer { IOObjectRelease(service) }

        guard
            let idleTimeProperty = IORegistryEntryCreateCFProperty(
                service,
                "HIDIdleTime" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue()
        else {
            return nil
        }

        if let idleTime = idleTimeProperty as? NSNumber {
            return Int(truncating: idleTime) / 1_000_000_000
        }

        if let idleTimeData = idleTimeProperty as? Data, idleTimeData.count >= MemoryLayout<UInt64>.size {
            var nanoseconds: UInt64 = 0
            _ = withUnsafeMutableBytes(of: &nanoseconds) { destination in
                idleTimeData.copyBytes(to: destination)
            }
            return Int(nanoseconds / 1_000_000_000)
        }

        return nil
    }
}
