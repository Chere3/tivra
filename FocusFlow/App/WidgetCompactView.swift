import SwiftUI

struct WidgetCompactView: View {
    @EnvironmentObject private var vm: PomodoroViewModel
    var isFloatingWindow = false

    var body: some View {
        GlassCard(padding: FFSpacing.sm) {
            VStack(spacing: FFSpacing.sm) {
                HStack {
                    PhaseBadge(phase: vm.phase)
                    Spacer()
                    Text(vm.isRunning ? "Live" : "Idle")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(vm.isRunning ? .green : .secondary)
                }

                TimerRingView(progress: vm.progress, timeString: vm.timeString, tint: vm.phase.tint, size: 120)

                HStack(spacing: FFSpacing.xs) {
                    Button(vm.isRunning ? "Pause" : "Start") { vm.toggleStartPause() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                    Button("Stop") { vm.stop() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(!vm.isRunning && vm.remainingSeconds == vm.currentPhaseDuration)
                }
            }
        }
        .frame(width: 280)
        .background {
            if isFloatingWindow {
                FloatingWindowConfigurator()
            }
        }
        .padding(8)
    }
}

struct MenuBarFocusView: View {
    @EnvironmentObject private var vm: PomodoroViewModel
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: FFSpacing.sm) {
            WidgetCompactView()
                .environmentObject(vm)

            Divider()

            HStack(spacing: FFSpacing.xs) {
                Button("Open App") { openWindow(id: "main") }
                Button("Widget") { openWindow(id: "widget") }
                Button("Settings") { openSettings() }
            }
            .controlSize(.small)

            Button("Quit FocusFlow", role: .destructive) {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.red)
        }
        .padding(FFSpacing.sm)
        .frame(width: 320)
    }
}
