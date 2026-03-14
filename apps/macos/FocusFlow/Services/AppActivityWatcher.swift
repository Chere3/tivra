import AppKit
import Foundation
import TivraCore

@MainActor
final class AppActivityWatcher {
    private struct ObservedApplication: Equatable {
        let bundleIdentifier: String
        let localizedName: String
        let processIdentifier: Int32
    }

    private let workspace: NSWorkspace
    private let pollInterval: TimeInterval
    private let onEvent: (TivraEvent) -> Void
    private var activationObserver: NSObjectProtocol?
    private var pollTimer: Timer?
    private var lastObservedApplication: ObservedApplication?

    init(
        workspace: NSWorkspace = .shared,
        pollInterval: TimeInterval = 5,
        onEvent: @escaping (TivraEvent) -> Void
    ) {
        self.workspace = workspace
        self.pollInterval = pollInterval
        self.onEvent = onEvent
    }

    func start() {
        guard activationObserver == nil, pollTimer == nil else { return }

        activationObserver = workspace.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor [weak self] in
                self?.handleActivation(notification)
            }
        }

        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.captureFrontmostApplicationIfNeeded()
            }
        }

        captureFrontmostApplicationIfNeeded()
    }

    func stop() {
        if let activationObserver {
            workspace.notificationCenter.removeObserver(activationObserver)
            self.activationObserver = nil
        }

        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func handleActivation(_ notification: Notification) {
        guard
            let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        else {
            captureFrontmostApplicationIfNeeded()
            return
        }

        publish(application: application, trigger: "activation")
    }

    private func captureFrontmostApplicationIfNeeded() {
        guard let application = workspace.frontmostApplication else {
            return
        }

        publish(application: application, trigger: "poll")
    }

    private func publish(application: NSRunningApplication, trigger: String) {
        let observedApplication = ObservedApplication(
            bundleIdentifier: application.bundleIdentifier ?? "unknown.bundle.id",
            localizedName: application.localizedName ?? application.bundleIdentifier ?? "Unknown App",
            processIdentifier: application.processIdentifier
        )

        guard observedApplication != lastObservedApplication else {
            TivraDebugLogger.log(
                .frontmostApp,
                level: .debug,
                payload: [
                    "bundle_id": observedApplication.bundleIdentifier,
                    "deduplicated": true,
                    "pid": Int(observedApplication.processIdentifier),
                    "trigger": trigger
                ]
            )
            return
        }

        lastObservedApplication = observedApplication

        do {
            let event = try TivraEvent(
                type: .appActive,
                source: .macos,
                payload: AppActivityPayload(
                    bundleIdentifier: observedApplication.bundleIdentifier,
                    localizedName: observedApplication.localizedName,
                    processIdentifier: observedApplication.processIdentifier
                )
            )
            TivraDebugLogger.log(
                .frontmostApp,
                level: .info,
                payload: [
                    "bundle_id": observedApplication.bundleIdentifier,
                    "event_type": event.type.rawValue,
                    "name": observedApplication.localizedName,
                    "pid": Int(observedApplication.processIdentifier),
                    "trigger": trigger,
                    "ts": event.ts
                ]
            )
            onEvent(event)
        } catch {
            TivraDebugLogger.log(
                .frontmostApp,
                level: .error,
                payload: [
                    "error": error.localizedDescription,
                    "trigger": trigger
                ]
            )
        }
    }
}
