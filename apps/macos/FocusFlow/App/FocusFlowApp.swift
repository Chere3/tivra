import SwiftUI
import TivraCore

@main
struct FocusFlowApp: App {
    @StateObject private var timerVM: PomodoroViewModel
    private let activityTrackingController: ActivityTrackingController

    init() {
        let secretStore = AppKeychainSecretStore.shared
        DatabaseEncryptionSettings.configure(
            DatabaseEncryptionConfiguration(
                mode: ProcessInfo.processInfo.flagEnabled("TIVRA_ENABLE_SQLCIPHER")
                    ? .sqlCipher
                    : .prepared,
                keyProvider: {
                    try secretStore.databaseEncryptionKey()
                }
            )
        )

        _timerVM = StateObject(wrappedValue: PomodoroViewModel())
        activityTrackingController = ActivityTrackingController(databaseManager: .shared)
    }

    var body: some Scene {
        WindowGroup("FocusFlow", id: "main") {
            ContentView()
                .environmentObject(timerVM)
                .frame(minWidth: 560, minHeight: 460)
                .task {
                    activityTrackingController.start()
                }
        }
        .windowToolbarStyle(.unified)
        .windowResizability(.contentSize)

        Window("Focus Widget", id: "widget") {
            WidgetCompactView(isFloatingWindow: true)
                .environmentObject(timerVM)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 300, height: 250)

        MenuBarExtra("FocusFlow", systemImage: "timer") {
            MenuBarFocusView()
                .environmentObject(timerVM)
        }

        Settings {
            SettingsView()
                .environmentObject(timerVM)
                .frame(minWidth: 700, minHeight: 540)
        }
    }
}
