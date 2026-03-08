import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var vm: PomodoroViewModel

    var body: some View {
        VStack(spacing: 20) {
            Text(vm.phase.title)
                .font(.title)
                .fontWeight(.semibold)

            Text(vm.timeString)
                .font(.system(size: 64, weight: .bold, design: .rounded))
                .monospacedDigit()

            HStack(spacing: 12) {
                Picker("Profile", selection: $vm.settings.selectedProfile) {
                    ForEach(FocusProfile.allCases) { profile in
                        Text(profile.title).tag(profile)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(vm.isRunning)
            }

            HStack(spacing: 12) {
                Button(vm.isRunning ? "Pause" : "Start") {
                    vm.toggleStartPause()
                }
                .keyboardShortcut(.space, modifiers: [])

                Button("Stop") {
                    vm.stop()
                }
                .disabled(!vm.isRunning && vm.remainingSeconds == vm.currentPhaseDuration)
            }

            Text("Raycast categories: \(vm.selectedProfileCategories)")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Enable Raycast Focus integration", isOn: $vm.settings.enableRaycast)
                Toggle("Enable Do Not Disturb integration", isOn: $vm.settings.enableDND)
                Toggle("Auto-start break after focus", isOn: $vm.settings.autoStartBreak)
                Toggle("Auto-start next focus after break", isOn: $vm.settings.autoStartFocus)
            }
            .toggleStyle(.switch)
            .padding(.top, 8)

            Spacer()
        }
        .padding(24)
    }
}
