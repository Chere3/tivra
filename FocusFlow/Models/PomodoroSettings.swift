import Foundation

enum FocusProfile: String, CaseIterable, Codable, Identifiable {
    case deepWork
    case coding
    case study

    var id: String { rawValue }

    var title: String {
        switch self {
        case .deepWork: return "Deep Work"
        case .coding: return "Coding"
        case .study: return "Study"
        }
    }
}

struct PomodoroSettings: Codable {
    var focusMinutes: Int = 25
    var shortBreakMinutes: Int = 5

    var enableRaycast: Bool = true
    var enableDND: Bool = true
    var useOnlyMacDND: Bool = true

    var selectedProfile: FocusProfile = .deepWork
    var categoriesDeepWork: String = "social,news,gaming"
    var categoriesCoding: String = "social,news"
    var categoriesStudy: String = "social,gaming,video"

    var dndOnShortcutName: String = "Focus On"
    var dndOffShortcutName: String = "Focus Off"

    // Optional Raycast deeplinks. Keep empty to force native Shortcuts path.
    var dndOnDeeplink: String = ""
    var dndOffDeeplink: String = ""

    var autoStartBreak: Bool = true
    var autoStartFocus: Bool = false
}
