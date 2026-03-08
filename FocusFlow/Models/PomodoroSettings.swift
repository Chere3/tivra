import Foundation

struct PomodoroSettings: Codable {
    var focusMinutes: Int = 25
    var shortBreakMinutes: Int = 5

    var enableRaycast: Bool = true
    var enableDND: Bool = true

    var raycastBlockCategories: String = "social,gaming"
    var dndOnShortcutName: String = "Focus On"
    var dndOffShortcutName: String = "Focus Off"

    // Optional Raycast deeplinks. Keep empty to force native Shortcuts path.
    var dndOnDeeplink: String = ""
    var dndOffDeeplink: String = ""

    var autoStartBreak: Bool = true
    var autoStartFocus: Bool = false
}
