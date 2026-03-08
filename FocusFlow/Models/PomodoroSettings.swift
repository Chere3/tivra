import Foundation

struct PomodoroSettings: Codable {
    var focusMinutes: Int = 25
    var shortBreakMinutes: Int = 5

    var enableRaycast: Bool = true
    var enableDND: Bool = true

    var raycastBlockCategories: String = "social,gaming"
    var dndOnShortcutName: String = "Focus On"
    var dndOffShortcutName: String = "Focus Off"

    // If set, these Raycast deeplinks are used instead of Shortcuts.
    var dndOnDeeplink: String = "raycast://extensions/yakitrak/do-not-disturb/toggle"
    var dndOffDeeplink: String = "raycast://extensions/yakitrak/do-not-disturb/toggle"

    var autoStartBreak: Bool = true
    var autoStartFocus: Bool = false
}
