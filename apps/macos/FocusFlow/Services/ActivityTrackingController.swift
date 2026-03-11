import Foundation
import OSLog
import TivraCore

@MainActor
final class ActivityTrackingController {
    private let logger = Logger(subsystem: "com.chere3.focusflow", category: "activity-tracking")
    private let eventRecorder: ActivityEventRecorder
    private let appActivityWatcher: AppActivityWatcher
    private let idleMonitor: IdleMonitor
    private var hasStarted = false

    init(databaseManager: DatabaseManager = .shared) {
        let eventRecorder = ActivityEventRecorder(databaseManager: databaseManager)
        self.eventRecorder = eventRecorder
        self.appActivityWatcher = AppActivityWatcher(onEvent: eventRecorder.persist)
        self.idleMonitor = IdleMonitor(onEvent: eventRecorder.persist)
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true

        logger.debug("Starting activity tracking services")
        appActivityWatcher.start()
        idleMonitor.start()
    }

    func stop() {
        guard hasStarted else { return }
        hasStarted = false

        appActivityWatcher.stop()
        idleMonitor.stop()
    }
}

private final class ActivityEventRecorder {
    private let databaseManager: DatabaseManager
    private let queue = DispatchQueue(label: "com.chere3.focusflow.activity-events", qos: .utility)
    private let logger = Logger(subsystem: "com.chere3.focusflow", category: "activity-recorder")

    init(databaseManager: DatabaseManager) {
        self.databaseManager = databaseManager
    }

    func persist(_ event: TivraEvent) {
        queue.async { [databaseManager, logger] in
            var storedEvent = event

            do {
                try databaseManager.insert(&storedEvent)
            } catch {
                logger.error("Failed to persist activity event \(event.type.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
