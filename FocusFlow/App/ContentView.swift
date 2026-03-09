import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var vm: PomodoroViewModel
    @Environment(\.openSettings) private var openSettings

    private var phaseGradient: LinearGradient {
        switch vm.phase {
        case .focus:
            return LinearGradient(
                colors: [Color.red.opacity(0.30), Color.orange.opacity(0.12), Color.clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .shortBreak:
            return LinearGradient(
                colors: [Color.blue.opacity(0.30), Color.cyan.opacity(0.12), Color.clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var borderColor: Color {
        switch vm.phase {
        case .focus: return .red
        case .shortBreak: return .blue
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(NSColor.windowBackgroundColor))

            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(phaseGradient, lineWidth: 4)
                .blur(radius: 0.2)

            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(borderColor.opacity(0.18), lineWidth: 1)

            ScrollView {
                VStack(spacing: 18) {
                HStack {
                    Text("FocusFlow")
                        .font(.title3.weight(.semibold))

                    Spacer()

                    Button {
                        openSettings()
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .buttonStyle(.bordered)
                }

                Spacer(minLength: 0)

                Text(vm.phase.title)
                    .font(.headline)
                    .foregroundStyle(.secondary)

                ZStack {
                    Circle()
                        .stroke(Color.secondary.opacity(0.2), lineWidth: 10)

                    Circle()
                        .trim(from: 0, to: vm.progress)
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.25), value: vm.progress)

                    Text(vm.timeString)
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                .frame(width: 240, height: 240)

                Picker("Profile", selection: $vm.settings.selectedProfile) {
                    ForEach(FocusProfile.allCases) { profile in
                        Text(profile.title).tag(profile)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 420)
                .disabled(vm.isRunning)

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

                Text("Categories: \(vm.selectedProfileCategories)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .textSelection(.enabled)

                Spacer(minLength: 0)
            }
                .padding(20)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.automatic)
        }
        .padding(8)
    }
}
