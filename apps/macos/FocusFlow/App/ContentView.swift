import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var vm: PomodoroViewModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ScrollView {
            VStack(spacing: FFSpacing.lg) {
                header

                GlassCard {
                    VStack(spacing: FFSpacing.md) {
                        PhaseBadge(phase: vm.phase)
                        Text(vm.phase.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        TimerRingView(
                            progress: vm.progress,
                            timeString: vm.timeString,
                            tint: vm.phase.tint,
                            size: 260
                        )
                        .padding(.vertical, FFSpacing.xs)

                        profileSection
                        controls
                    }
                    .frame(maxWidth: .infinity)
                }

                footer
            }
            .padding(FFSpacing.lg)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollIndicators(.automatic)
        .background {
            LinearGradient(
                colors: [vm.phase.tint.opacity(0.08), Color.clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .animation(.easeInOut(duration: 0.2), value: vm.phase)
    }

    private var header: some View {
        HStack(spacing: FFSpacing.sm) {
            Label("FocusFlow", systemImage: "timer")
                .font(.title3.weight(.semibold))

            Spacer()

            Button {
                openSettings()
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .buttonStyle(.bordered)
        }
    }

    private var profileSection: some View {
        VStack(alignment: .leading, spacing: FFSpacing.xs) {
            Text("Profile")
                .font(.caption)
                .foregroundStyle(.secondary)

            Picker("Profile", selection: $vm.settings.selectedProfile) {
                ForEach(FocusProfile.allCases) { profile in
                    Text(profile.title).tag(profile)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .disabled(vm.isRunning)

            Text("Categories: \(vm.selectedProfileCategories)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .textSelection(.enabled)
        }
    }

    private var controls: some View {
        HStack(spacing: FFSpacing.sm) {
            Button(vm.isRunning ? "Pause" : "Start") {
                vm.toggleStartPause()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.space, modifiers: [])

            Button("Stop") {
                vm.stop()
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(!vm.isRunning && vm.remainingSeconds == vm.currentPhaseDuration)
        }
    }

    private var footer: some View {
        HStack {
            Text(vm.isRunning ? "Session running" : "Ready")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text("⌘, for Preferences")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }
}
