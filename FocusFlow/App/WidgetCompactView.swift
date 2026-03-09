import SwiftUI

struct WidgetCompactView: View {
    @EnvironmentObject private var vm: PomodoroViewModel
    var isFloatingWindow = false

    var body: some View {
        VStack(spacing: 12) {
            Text(vm.phase.title)
                .font(.headline)

            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.22), lineWidth: 8)

                Circle()
                    .trim(from: 0, to: vm.progress)
                    .stroke(
                        AngularGradient(colors: [.blue, .purple, .pink], center: .center),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.2), value: vm.progress)

                Text(vm.timeString)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: 130, height: 130)

            HStack(spacing: 8) {
                Button(vm.isRunning ? "Pause" : "Start") {
                    vm.toggleStartPause()
                }
                .buttonStyle(.borderedProminent)

                Button("Stop") {
                    vm.stop()
                }
                .buttonStyle(.bordered)
                .disabled(!vm.isRunning && vm.remainingSeconds == vm.currentPhaseDuration)
            }
        }
        .padding(14)
        .frame(width: 280)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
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
        VStack(alignment: .leading, spacing: 10) {
            WidgetCompactView()
                .environmentObject(vm)

            Divider()

            HStack {
                Button("Open App") { openWindow(id: "main") }
                Button("Widget Window") { openWindow(id: "widget") }
                Button("Settings") { openSettings() }
            }

            Button("Quit FocusFlow") {
                NSApplication.shared.terminate(nil)
            }
            .foregroundStyle(.red)
        }
        .padding(10)
        .frame(width: 320)
    }
}
