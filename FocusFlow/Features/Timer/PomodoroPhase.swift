import Foundation

enum PomodoroPhase {
    case focus
    case shortBreak

    var title: String {
        switch self {
        case .focus: return "Focus"
        case .shortBreak: return "Break"
        }
    }
}
