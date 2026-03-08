import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var vm: PomodoroViewModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.accentColor.opacity(0.12), Color(NSColor.windowBackgroundColor)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    HStack {
                        Text(vm.phase.title)
                            .font(.title2)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)

                        Spacer()

                        Button {
                            openSettings()
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                        .buttonStyle(.bordered)
                    }

                    timerCard

                    profileCard

                    controlsCard
                }
                .padding(24)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.automatic)
        }
    }

    private var timerCard: some View {
        card {
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(Color.secondary.opacity(0.2), lineWidth: 12)

                    Circle()
                        .trim(from: 0, to: vm.progress)
                        .stroke(
                            AngularGradient(colors: [.blue, .purple, .pink], center: .center),
                            style: StrokeStyle(lineWidth: 12, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.25), value: vm.progress)

                    Text(vm.timeString)
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                .frame(width: 230, height: 230)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var profileCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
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
    }

    private var controlsCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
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

                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Enable Raycast Focus integration", isOn: $vm.settings.enableRaycast)
                    Toggle("Use only macOS DND", isOn: $vm.settings.useOnlyMacDND)
                    Toggle("Enable Do Not Disturb integration", isOn: $vm.settings.enableDND)
                    Toggle("Auto-start break after focus", isOn: $vm.settings.autoStartBreak)
                    Toggle("Auto-start next focus after break", isOn: $vm.settings.autoStartFocus)
                }
                .toggleStyle(.switch)
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
            )
    }
}
