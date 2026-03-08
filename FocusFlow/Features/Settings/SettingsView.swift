import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vm: PomodoroViewModel

    var body: some View {
        Form {
            Section("Durations") {
                Stepper("Focus: \(vm.settings.focusMinutes) min", value: $vm.settings.focusMinutes, in: 5...120, step: 5)
                Stepper("Break: \(vm.settings.shortBreakMinutes) min", value: $vm.settings.shortBreakMinutes, in: 1...30)
            }

            Section("Raycast Focus") {
                Toggle("Enable", isOn: $vm.settings.enableRaycast)
                TextField("Categories (comma-separated)", text: $vm.settings.raycastBlockCategories)
                    .textFieldStyle(.roundedBorder)
                Text("Example: social,gaming,news")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Do Not Disturb") {
                Toggle("Enable", isOn: $vm.settings.enableDND)

                TextField("Raycast deeplink (ON)", text: $vm.settings.dndOnDeeplink)
                    .textFieldStyle(.roundedBorder)
                TextField("Raycast deeplink (OFF)", text: $vm.settings.dndOffDeeplink)
                    .textFieldStyle(.roundedBorder)

                TextField("Fallback shortcut name (ON)", text: $vm.settings.dndOnShortcutName)
                    .textFieldStyle(.roundedBorder)
                TextField("Fallback shortcut name (OFF)", text: $vm.settings.dndOffShortcutName)
                    .textFieldStyle(.roundedBorder)

                Text("If deeplinks are set, app uses Raycast. Otherwise it falls back to Apple Shortcuts.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
    }
}
