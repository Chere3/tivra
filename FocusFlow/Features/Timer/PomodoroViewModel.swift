import Foundation

@MainActor
final class PomodoroViewModel: ObservableObject {
    @Published var settings = PomodoroSettings()
    @Published var phase: PomodoroPhase = .focus
    @Published var isRunning = false
    @Published var remainingSeconds: Int

    private var timer: Timer?
    private let raycast: RaycastFocusControlling
    private let dnd: DNDControlling

    init(raycast: RaycastFocusControlling = RaycastFocusService(), dnd: DNDControlling = DoNotDisturbService()) {
        self.raycast = raycast
        self.dnd = dnd
        self.remainingSeconds = 25 * 60
    }

    var currentPhaseDuration: Int {
        switch phase {
        case .focus: return settings.focusMinutes * 60
        case .shortBreak: return settings.shortBreakMinutes * 60
        }
    }

    var timeString: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var progress: Double {
        let total = max(currentPhaseDuration, 1)
        let completed = max(total - remainingSeconds, 0)
        return min(max(Double(completed) / Double(total), 0), 1)
    }

    func toggleStartPause() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    var selectedProfileCategories: String {
        switch settings.selectedProfile {
        case .deepWork: return settings.categoriesDeepWork
        case .coding: return settings.categoriesCoding
        case .study: return settings.categoriesStudy
        }
    }

    func start() {
        if remainingSeconds <= 0 {
            remainingSeconds = currentPhaseDuration
        }

        if settings.enableRaycast, !settings.useOnlyMacDND, phase == .focus {
            raycast.start(
                goal: "\(settings.selectedProfile.title) Session",
                durationSeconds: remainingSeconds,
                categories: selectedProfileCategories,
                mode: "block"
            )
        }

        if settings.enableDND {
            dnd.enable(shortcutName: settings.dndOnShortcutName, deeplink: settings.dndOnDeeplink)
        }

        isRunning = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func pause() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    func stop() {
        pause()
        remainingSeconds = currentPhaseDuration

        if settings.enableRaycast, !settings.useOnlyMacDND {
            raycast.complete()
        }
        if settings.enableDND {
            dnd.disable(shortcutName: settings.dndOffShortcutName, deeplink: settings.dndOffDeeplink)
        }
    }

    private func tick() {
        guard isRunning else { return }
        if remainingSeconds > 0 {
            remainingSeconds -= 1
            return
        }

        phaseCompleted()
    }

    private func phaseCompleted() {
        pause()

        if settings.enableRaycast, !settings.useOnlyMacDND, phase == .focus {
            raycast.complete()
        }
        if settings.enableDND {
            dnd.disable(shortcutName: settings.dndOffShortcutName, deeplink: settings.dndOffDeeplink)
        }

        switch phase {
        case .focus:
            phase = .shortBreak
            remainingSeconds = currentPhaseDuration
            if settings.autoStartBreak {
                start()
            }
        case .shortBreak:
            phase = .focus
            remainingSeconds = currentPhaseDuration
            if settings.autoStartFocus {
                start()
            }
        }
    }
}
