import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var vm: PomodoroViewModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                timerSection
                profileSection
                controlsSection
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }

    private var header: some View {
        HStack {
            Text(vm.phase.title)
                .font(.title2.weight(.semibold))

            Spacer()

            Button {
                openSettings()
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .buttonStyle(.bordered)
        }
    }

    private var timerSection: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 10)

                Circle()
                    .trim(from: 0, to: vm.progress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.25), value: vm.progress)

                Text(vm.timeString)
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: 220, height: 220)
        }
        .frame(maxWidth: .infinity)
    }

    private var profileSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Focus Profile")
                .font(.headline)

            Picker("Profile", selection: $vm.settings.selectedProfile) {
                ForEach(FocusProfile.allCases) { profile in
                    Text(profile.title).tag(profile)
                }
            }
            .pickerStyle(.segmented)
            .disabled(vm.isRunning)

            Text("Raycast categories: \(vm.selectedProfileCategories)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button(vm.isRunning ? "Pause" : "Start") {
                    vm.toggleStartPause()
                }
                .keyboardShortcut(.space, modifiers: [])
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Stop") {
                    vm.stop()
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(!vm.isRunning && vm.remainingSeconds == vm.currentPhaseDuration)
            }

            Divider()

            Toggle("Enable Raycast Focus integration", isOn: $vm.settings.enableRaycast)
            Toggle("Use only macOS DND", isOn: $vm.settings.useOnlyMacDND)
            Toggle("Enable Do Not Disturb integration", isOn: $vm.settings.enableDND)
            Toggle("Auto-start break after focus", isOn: $vm.settings.autoStartBreak)
            Toggle("Auto-start next focus after break", isOn: $vm.settings.autoStartFocus)
        }
    }
}
