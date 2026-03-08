import SwiftUI

@main
struct FocusFlowApp: App {
    @StateObject private var timerVM = PomodoroViewModel()

    var body: some Scene {
        WindowGroup("FocusFlow") {
            ContentView()
                .environmentObject(timerVM)
                .frame(minWidth: 500, minHeight: 360)
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView()
                .environmentObject(timerVM)
                .frame(width: 520)
        }
    }
}
